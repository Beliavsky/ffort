"""Exercise the checked two-hop scope/stepper/stage callback identity."""
import argparse
from pathlib import Path
import subprocess
import tempfile

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("--candidate", type=Path, required=True)
parser.add_argument("--gnu", type=Path, required=True)
args = parser.parse_args()
exe, gnu = args.candidate.resolve(), args.gnu.resolve()
base = Path(__file__).resolve().parents[1]
source = (base / "scoped_ode_callbacks" / "witness.f90").read_text(encoding="ascii")
stage = """subroutine stage(y,dy,t,h,yout,yerr,slope)
    implicit none
    real, intent(in) :: y(:),dy(:),t,h
    real, intent(out) :: yout(:),yerr(:)
    real :: first(size(y)),second(size(y)),mid(size(y))
    interface
        subroutine slope(t,y,dy)
            implicit none
            real, intent(in) :: t
            real, intent(in) :: y(:)
            real, intent(out) :: dy(:)
        end subroutine
    end interface
    call slope(t,y,first)
    mid=y+0.5*h*first
    call slope(t+0.5*h,mid,second)
    yout=y+h*second
    yerr=second-first
end subroutine
"""
proto = stage.split("    call slope(t,y,first)")[0].replace(
    "    real :: first(size(y)),second(size(y)),mid(size(y))\n", "") + "end subroutine\n"
source = source.replace("    end interface\nend module\n",
    "".join("        "+line+"\n" for line in proto.splitlines())+"    end interface\nend module\n", 1)
source = source.replace("\nsubroutine step(y,dy,t,h,eps,scale,used,next,slope)\n",
    "\nsubroutine step(y,dy,t,h,eps,scale,used,next,slope)\n    use kernels, only: stage\n", 1)
source = source.replace("    real :: update(size(y))\n", "    real :: update(size(y)),err(size(y))\n", 1)
source = source.replace("    call slope(t,y,update)\n    y=y+h*update\n",
    "    call stage(y,dy,t,h,update,err,slope)\n    y=update\n", 1) + stage

with tempfile.TemporaryDirectory() as wd:
    p = Path(wd, "relay.f90")

    def run(*cmd):
        return subprocess.run(cmd, cwd=wd, text=True, capture_output=True, timeout=30)

    p.write_text(source, encoding="ascii")
    ref = Path(wd, "reference")
    built = run(gnu, "-std=f2018", "-fcheck=all", p, "-o", ref)
    assert built.returncode == 0, built
    g, f = run(ref), run(exe, p)
    assert g.returncode == f.returncode == 0 and g.stdout == f.stdout == "   18.00\n", (g, f)

    coefficients = source.replace("    real :: first(size(y)),second(size(y)),mid(size(y))",
                                  "    real, parameter :: half=1.0/2.0, shift=half+half/2.0\n"
                                  "    real :: first(size(y)),second(size(y)),mid(size(y))", 1)
    coefficients = coefficients.replace("mid=y+0.5*h*first", "mid=y+half*h*first", 1)
    coefficients = coefficients.replace("call slope(t+0.5*h,mid,second)", "call slope(t+shift*h,mid,second)", 1)
    p.write_text(coefficients, encoding="ascii")
    f = run(exe, p)
    assert f.returncode == 0 and f.stdout == "   18.00\n", f

    for before, after in (
        ("    call stage(y,dy,t,h,update,err,slope)", "    if (h>0.0) call stage(y,dy,t,h,update,err,slope)"),
        ("    call stage(y,dy,t,h,update,err,slope)", "    call stage(y,dy,t,h,update,update,slope)"),
        ("    call slope(t+0.5*h,mid,second)", "    if (h>0.0) call slope(t+0.5*h,mid,second)"),
        ("    yerr=second-first", "    print *, h\n    yerr=second-first"),
    ):
        assert before in source
        p.write_text(source.replace(before, after, 1), encoding="ascii")
        f = run(exe, "--check", p)
        assert f.returncode != 0 and not f.stdout, (after, f)

    guard = """module extent_guard
    implicit none
contains
    function extents(a,b,c,d,tag)
        integer, intent(in) :: a,b,c,d
        character(*), intent(in) :: tag
        integer :: extents
        if (a==b .and. b==c .and. c==d) then
            extents=a
        else
            write (*,*) 'bad stage shapes',tag
            stop 'stage shape assertion'
        end if
    end function
end module
"""
    asserted = guard + source.replace(
        "\nsubroutine stage(y,dy,t,h,yout,yerr,slope)\n",
        "\nsubroutine stage(y,dy,t,h,yout,yerr,slope)\n    use extent_guard, only: extents\n", 1)
    asserted = asserted.replace("    real :: first(size(y)),second(size(y)),mid(size(y))",
                                "    integer :: count\n    real :: first(size(y)),second(size(y)),mid(size(y))")
    asserted = asserted.replace("    call slope(t,y,first)",
                                "    count=extents(size(y),size(dy),size(yout),size(yerr),'stage')\n"
                                "    call slope(t,y,first)")
    p.write_text(asserted, encoding="ascii")
    built = run(gnu, "-std=f2018", "-fcheck=all", p, "-o", ref)
    assert built.returncode == 0, built
    g, f = run(ref), run(exe, p)
    assert g.returncode == f.returncode == 0 and g.stdout == f.stdout == "   18.00\n", (g, f)

    wrong_shape = asserted.replace("err(size(y))", "err(1)", 1)
    p.write_text(wrong_shape, encoding="ascii")
    f = run(exe, p)
    assert f.returncode != 0 and "scoped ODE stage array extents differ" in f.stderr and not f.stdout, f

    for before, after in (("b==c", "b/=c"), ("extents=a", "extents=b"),
                          ("size(yout),size(yerr)", "size(yout),size(yout)"),
                          ("stop 'stage shape assertion'", "return")):
        p.write_text(asserted.replace(before, after, 1), encoding="ascii")
        f = run(exe, "--check", p)
        assert f.returncode != 0 and not f.stdout, (after, f)

    fail_module = """module retry_diagnostics
    implicit none
contains
    subroutine fail_step(tag)
        character(*), intent(in) :: tag
        write (*,*) 'step rejected:',tag
        stop 'step stopped'
    end subroutine
    function three_extents(a,b,c,tag)
        integer, intent(in) :: a,b,c
        character(*), intent(in) :: tag
        integer :: three_extents
        if (a==b .and. b==c) then
            three_extents=a
        else
            write (*,*) 'bad stepper shapes',tag
            stop 'stepper shape assertion'
        end if
    end function
end module
"""
    retry = fail_module + source.replace("    use kernels, only: stage\n",
        "    use kernels, only: stage\n    use retry_diagnostics, only: fail_step,three_extents\n", 1)
    retry = retry.replace("    real :: update(size(y)),err(size(y))\n",
        "    real :: update(size(y)),err(size(y)),trial,errmax,trial_next\n"
        "    real, parameter :: shrink=0.5\n    integer :: nshape\n", 1)
    old = ("    call stage(y,dy,t,h,update,err,slope)\n    y=update\n"
           "    t=t+h\n    used=h\n    next=h\n")
    new = """    nshape=three_extents(size(y),size(dy),size(scale),'retry step')
    trial=h
    do
        call stage(y,dy,t,trial,update,err,slope)
        errmax=maxval(abs(err(:)/scale(:)))
        if (errmax<=0.5) exit
        trial_next=sign(max(abs(shrink*trial),0.01),trial)
        if (trial_next==trial) call fail_step('trial stalled')
        trial=trial_next
    end do
    y(:)=update(:)
    t=t+trial
    used=trial
    next=2.0*trial
"""
    assert retry.count(old)==1
    retry = retry.replace(old,new,1).replace("yerr=second-first","yerr=abs(h)",1)
    p.write_text(retry, encoding="ascii")
    built = run(gnu, "-std=f2018", "-fcheck=all", p, "-o", ref)
    assert built.returncode == 0, built
    g, f = run(ref), run(exe, p)
    assert g.returncode == f.returncode == 0 and g.stdout == f.stdout == "    9.00\n", (g,f)

    stalled = retry.replace("trial_next==trial", "trial_next/=trial",1)
    p.write_text(stalled, encoding="ascii")
    f = run(exe,p)
    assert f.returncode != 0 and not f.stdout and "scoped ODE: trial stalled" in f.stderr, f

    for before, after in (
        ("if (errmax<=0.5) exit", "if (errmax<=0.5) cycle"),
        ("if (errmax<=0.5) exit", "exit"),
        ("        call stage(y,dy,t,trial,update,err,slope)", "        if (trial>0.0) call stage(y,dy,t,trial,update,err,slope)"),
        ("        if (trial_next==trial) call fail_step('trial stalled')", "        call fail_step('trial stalled')"),
        ("        stop 'step stopped'", "        return"),
    ):
        p.write_text(retry.replace(before,after,1), encoding="ascii")
        f = run(exe, "--check", p)
        assert f.returncode != 0 and not f.stdout, (after,f)

    p.write_text(retry.replace("if (errmax<=0.5) exit","if (errmax<0.0) exit",1)
                 .replace("if (trial_next==trial)","if (trial_next<0.0)",1), encoding="ascii")
    f = run(exe,"--max-steps","10000",p)
    assert f.returncode != 0 and not f.stdout and "step limit" in f.stderr.lower(), f

    bounded = fail_module + source.replace("\nsubroutine integrate(y,t0,t1,eps,h0,hmin,slope,step)\n",
        "\nsubroutine integrate(y,t0,t1,eps,h0,hmin,slope,step)\n    use retry_diagnostics, only: fail_step\n", 1)
    bounded = bounded.replace("    real :: t,h,used,next\n",
        "    real :: t,h,used,next\n    integer :: j\n    real, parameter :: fraction=1.0/2.0\n",1)
    start = """    h=t1-t0
    call slope(t,y,dy)
    scale=1.0
    call step(y,dy,t,h,eps,scale,used,next,slope)
"""
    stopped = """    h=(t1-t0)*fraction
    do j=1,4
        call slope(t,y,dy)
        scale(:)=1.0
        call step(y,dy,t,h,eps,scale,used,next,slope)
        if (t>=t1) then
            y(:)=y(:)
            return
        end if
        if (next<hmin) call fail_step('next step too small')
    end do
    call fail_step('integration did not reach endpoint')
"""
    assert bounded.count(start)==1
    bounded = bounded.replace(start,stopped,1)
    p.write_text(bounded, encoding="ascii")
    built = run(gnu, "-std=f2018", "-fcheck=all", p, "-o", ref)
    assert built.returncode == 0, built
    g, f = run(ref), run(exe, p)
    assert g.returncode == f.returncode == 0 and g.stdout == f.stdout == "   18.00\n", (g,f)
    p.write_text(bounded.replace("if (t>=t1)","if (t>=t1+100.0)"), encoding="ascii")
    f = run(exe,p)
    assert f.returncode != 0 and not f.stdout and "scoped ODE: integration did not reach endpoint" in f.stderr, f
    p.write_text(bounded.replace("if (t>=t1)","if (t>=t1+100.0)")
                        .replace("if (next<hmin)","if (next>hmin)"), encoding="ascii")
    f = run(exe,p)
    assert f.returncode != 0 and not f.stdout and "scoped ODE: next step too small" in f.stderr, f

    for changed in (bounded.replace("do j=1,4", "do j=1,4\n        return"),
                    bounded.replace("return\n        end if","end if\n        return"),
                    bounded.replace("y(:)=y(:)", "y(2:)=y(2:)")):
        p.write_text(changed, encoding="ascii")
        f = run(exe,"--check",p)
        assert f.returncode != 0 and not f.stdout, f

    paths = """module saved_path_sample
    implicit none
    real, pointer :: xp(:) => null()
    real, pointer :: yp(:,:) => null()
    real :: distance
    integer :: accepted
    logical, save :: save_steps=.false.
end module
"""
    guarded_path = paths + bounded.replace("    use retry_diagnostics, only: fail_step\n",
        "    use retry_diagnostics, only: fail_step\n    use saved_path_sample\n",1)
    guarded_path = guarded_path.replace("    t=t0\n",
        "    accepted=0\n    t=t0\n    nullify(xp,yp)\n"
        "    if (save_steps) then\n        allocate(xp(2))\n        allocate(yp(size(y),2))\n    end if\n",1)
    guarded_path = guarded_path.replace("        if (t>=t1) then\n",
        "        accepted=accepted+1\n"
        "        if (save_steps .and. abs(distance)>1.0) xp(1)=t\n"
        "        if (t>=t1) then\n",1)
    p.write_text(guarded_path, encoding="ascii")
    f = run(exe,p)
    assert f.returncode==0 and f.stdout=="   18.00\n" and not f.stderr,f
    # Do not run undefined DISTANCE through GNU. A defined reference should
    # nevertheless have the same output when the path flag is false.
    p.write_text(guarded_path.replace("real :: distance","real :: distance=0.0"), encoding="ascii")
    built=run(gnu,"-std=f2018","-fcheck=all",p,"-o",ref)
    assert built.returncode==0,built
    g=run(ref)
    assert g.returncode==0 and g.stdout==f.stdout,g
    p.write_text(guarded_path.replace("save_steps=.false.","save_steps=.true."), encoding="ascii")
    f=run(exe,p)
    assert f.returncode!=0 and not f.stdout and "scoped ODE saved paths are not yet supported" in f.stderr,f
    p.write_text(guarded_path.replace("if (save_steps .and.","if (save_steps .or.",1), encoding="ascii")
    f=run(exe,"--check",p)
    assert f.returncode!=0 and not f.stdout,f
    occupied = guarded_path.replace("    total=run_scoped(x)",
        "    call fill_path()\n    total=run_scoped(x)",1)
    occupied += """
subroutine fill_path()
    use saved_path_sample
    implicit none
    allocate(yp(3,2))
end subroutine
"""
    p.write_text(occupied, encoding="ascii")
    f=run(exe,p)
    assert f.returncode!=0 and not f.stdout and "scoped ODE cannot discard an allocated saved path" in f.stderr,f
