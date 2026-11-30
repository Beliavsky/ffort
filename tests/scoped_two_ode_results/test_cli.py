"""Private two-leg ODE output and a guarded release between local statements."""
import argparse
from pathlib import Path
import subprocess
import tempfile
parser=argparse.ArgumentParser(description=__doc__)
parser.add_argument("--candidate", type=Path, required=True)
parser.add_argument("--gnu", type=Path, required=True)
a=parser.parse_args()
exe,gnu=a.candidate.resolve(),a.gnu.resolve()
base=Path(__file__).resolve().parents[1]
source=(base/"scoped_ode_callbacks"/"witness.f90").read_text(encoding="ascii")
source=source.replace("    real :: work(size(x))", "    real :: work(size(x)), first(size(x))",1)
line="    call integrate(work,0.0,2.0,1.0e-6,0.1,0.0,constant_slope,step)"
assert line in source
source=source.replace("    endpoint=work", "    first=work\n    work=2.0*x\n"+line+"\n    endpoint=first-work",1)
paths="""module local_path
    implicit none
    real, pointer :: xp(:) => null()
    real, pointer :: yp(:,:) => null()
end module
"""
release=paths+source.replace("    use kernels, only: integrate,step", "    use kernels, only: integrate,step\n    use local_path, only: xp,yp",1)
release=release.replace("    work=x\n","    work=x\n    if (associated(xp)) deallocate(xp,yp)\n",1)
held=release.replace("    total=run_scoped(x)","    call fill_path()\n    total=run_scoped(x)",1)
held+="""
subroutine fill_path()
    use local_path
    implicit none
    allocate(xp(2),yp(3,2))
end subroutine
"""
with tempfile.TemporaryDirectory() as d:
    p=Path(d,"two.f90")
    ref=Path(d,"reference")
    def run(*cmd):
        return subprocess.run(cmd,cwd=d,capture_output=True,text=True,timeout=30)
    for variant in (source,release,held):
        p.write_text(variant,encoding="ascii")
        built=run(gnu,"-std=f2018","-fcheck=all",p,"-o",ref)
        assert built.returncode==0,built
        g,f=run(ref),run(exe,p)
        assert g.returncode==f.returncode==0 and g.stdout==f.stdout=="   -6.00\n",(g,f)
    for wrong in (
        source.replace("    first=work","    first=x",1),
        source.replace("    work=2.0*x","    work=2.0*first",1),
        source.replace("    endpoint=first-work","    endpoint=work-first",1),
        source.replace("    work=2.0*x\n"+line,"    work=2.0*x",1),
        release.replace("    if (associated(xp))","    if (.not.associated(xp))",1),
        release.replace("deallocate(xp,yp)","deallocate(xp)",1),
    ):
        p.write_text(wrong,encoding="ascii")
        f=run(exe,"--check",p)
        assert f.returncode!=0 and not f.stdout,f
    p.write_text(release.replace("xp(:) => null()","xp(:)",1),encoding="ascii")
    f=run(exe,p)
    assert f.returncode!=0 and not f.stdout and "undefined" in f.stderr.lower(),f
    p.write_text(held.replace("allocate(xp(2),yp(3,2))","allocate(xp(2))"),encoding="ascii")
    f=run(exe,p)
    assert f.returncode!=0 and not f.stdout and "requires both targets allocated" in f.stderr,f
    p.write_text(held.replace("    total=run_scoped(x)\n    print '(f8.2)',total",
                             "    print '(f8.2)',run_scoped(x)",1),encoding="ascii")
    f=run(exe,p)
    assert f.returncode!=0 and not f.stdout,f
