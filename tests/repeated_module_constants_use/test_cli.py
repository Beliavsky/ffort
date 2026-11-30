"""Repeated bare USE of a constants-only host import preserves one identity."""
import argparse
from pathlib import Path
import subprocess
import tempfile

p = argparse.ArgumentParser(description=__doc__)
p.add_argument("--candidate", required=True, type=Path)
p.add_argument("--gnu", required=True, type=Path)
a = p.parse_args()
ff, gnu = a.candidate.resolve(), a.gnu.resolve()
source = """
module kinds_and_sizes
    implicit none
    integer, parameter :: dp=kind(1.0d0), width=4
end module
module operation
    use kinds_and_sizes
    implicit none
contains
    subroutine calculate(output)
        use kinds_and_sizes
        implicit none
        integer,intent(out) :: output
        real(dp) :: x(width)
        x=3.0_dp
        output=int(sum(x))
    end subroutine
end module
program demo
    use operation, only: calculate
    implicit none
    integer :: output
    call calculate(output)
    print '(i4)',output
end program
"""
with tempfile.TemporaryDirectory() as tmp:
    f, exe = Path(tmp)/"use.f90", Path(tmp)/"ref"

    def run(*args):
        return subprocess.run(args, cwd=tmp, capture_output=True, text=True, timeout=35)

    f.write_text(source)
    g = run(gnu, "-std=f2018", "-fcheck=all", f, "-o", exe)
    assert g.returncode == 0, g
    g, r = run(exe), run(ff, f)
    assert g.returncode == r.returncode == 0 and g.stdout == r.stdout, (g, r)
    assert r.stdout.split() == ["12"], r
    for altered in (
        source.replace("    use kinds_and_sizes\n", "", 1),
        source.replace("    integer, parameter :: dp=", "    integer :: shared\n    integer, parameter :: dp="),
        source.replace("        real(dp) :: x(width)", "        integer :: width\n        real(dp) :: x(width)"),
    ):
        f.write_text(altered)
        r = run(ff, "--check", f)
        assert r.returncode == 1 and "Backtrace" not in r.stderr, r
print("PASS repeated bare host constants USE, exact identity and conflict guards")
