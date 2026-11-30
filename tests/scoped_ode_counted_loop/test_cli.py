"""A single nonempty counted loop can repeat both required ODE relay calls."""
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
original = (base / "scoped_ode_callbacks" / "witness.f90").read_text(encoding="ascii")
straight = """    h=t1-t0
    call slope(t,y,dy)
    scale=1.0
    call step(y,dy,t,h,eps,scale,used,next,slope)
"""
loop = """    h=(t1-t0)*0.5
    do iteration=1,2
        call slope(t,y,dy)
        scale=1.0
        call step(y,dy,t,h,eps,scale,used,next,slope)
    end do
"""
assert original.count(straight) == 1
source = original.replace(straight, loop).replace("    real :: t,h,used,next\n",
                                                  "    real :: t,h,used,next\n    integer :: iteration\n", 1)

with tempfile.TemporaryDirectory() as wd:
    p = Path(wd, "ode_loop.f90")

    def run(*cmd):
        return subprocess.run(cmd, cwd=wd, text=True, capture_output=True, timeout=30)

    def compare(text, expected):
        p.write_text(text, encoding="ascii")
        ref = Path(wd, "reference")
        built = run(gnu, "-std=f2018", "-fcheck=all", p, "-o", ref)
        assert built.returncode == 0, built
        g, f = run(ref), run(exe, p)
        assert g.returncode == f.returncode == 0 and g.stdout == f.stdout == expected, (g, f)

    compare(source, "   18.00\n")
    # Three half-sized steps would overshoot, distinguishing repeated execution
    # from a single step or a no-op while keeping the reference exact.
    compare(source.replace("do iteration=1,2", "do iteration=1,3"), "   24.00\n")
    named = source.replace("    integer :: iteration", "    integer, parameter :: limit=1+1\n    integer :: iteration")
    compare(named.replace("do iteration=1,2", "do iteration=1,limit"), "   18.00\n")
    mutable = named.replace("integer, parameter :: limit=1+1", "integer :: limit")
    mutable = mutable.replace("do iteration=1,2", "limit=2\n    do iteration=1,limit")
    p.write_text(mutable, encoding="ascii")
    assert run(exe, "--check", p).returncode != 0

    counter_module = """module loop_counts
    implicit none
    integer :: accepted
end module
"""
    counted = counter_module + source.replace(
        "\nsubroutine integrate(y,t0,t1,eps,h0,hmin,slope,step)\n",
        "\nsubroutine integrate(y,t0,t1,eps,h0,hmin,slope,step)\n    use loop_counts, only: accepted\n", 1)
    counted = counted.replace("    t=t0\n", "    accepted=0\n    t=t0\n", 1)
    counted = counted.replace("        call step(y,dy,t,h,eps,scale,used,next,slope)\n",
                              "        call step(y,dy,t,h,eps,scale,used,next,slope)\n        accepted=accepted+1\n", 1)
    counted = counted.replace("    use analytic_scope_api, only: run_scoped\n",
                              "    use analytic_scope_api, only: run_scoped\n    use loop_counts, only: accepted\n", 1)
    counted = counted.replace("    print '(f8.2)',total", "    print '(f8.2,1x,i0)',total,accepted", 1)
    compare(counted, "   18.00 2\n")
    p.write_text(counted.replace("    accepted=0\n", "").replace(
        "    do iteration=1,2\n", "    do iteration=1,2\n        accepted=0\n"), encoding="ascii")
    assert run(exe, "--check", p).returncode != 0

    for before, after in (
        ("do iteration=1,2", "do iteration=2,1"),
        ("do iteration=1,2", "do iteration=1,10001"),
        ("do iteration=1,2", "do iteration=1,2,2"),
        ("do iteration=1,2", "do iteration=1,int(t1)"),
        ("        call slope(t,y,dy)", "        if (t>t0) call slope(t,y,dy)"),
        ("        call step(y,dy,t,h,eps,scale,used,next,slope)",
         "        if (t>t0) exit\n        call step(y,dy,t,h,eps,scale,used,next,slope)"),
        ("        call slope(t,y,dy)", "        cycle\n        call slope(t,y,dy)"),
        ("        call slope(t,y,dy)", "        print *, iteration\n        call slope(t,y,dy)"),
    ):
        p.write_text(source.replace(before, after, 1), encoding="ascii")
        f = run(exe, "--check", p)
        assert f.returncode != 0 and not f.stdout, (after, f)
