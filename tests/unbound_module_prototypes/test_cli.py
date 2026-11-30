"""Compile declarations without inventing executable external targets."""
import argparse
from pathlib import Path
import subprocess
import tempfile

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("--candidate", type=Path, required=True)
parser.add_argument("--gnu", type=Path, required=True)
args = parser.parse_args()
source = Path(__file__).with_name("case.f90").read_text()
with tempfile.TemporaryDirectory() as temp:
    f = Path(temp) / "case.f90"
    ref = Path(temp) / "reference.exe"

    def run(*argv):
        return subprocess.run(argv, cwd=temp, capture_output=True, timeout=35)

    f.write_text(source)
    build = run(args.gnu.resolve(), "-std=f2018", "-fcheck=all", f, "-o", ref)
    assert not build.returncode, build
    g, a = run(ref), run(args.candidate.resolve(), f)
    assert not g.returncode and not a.returncode and g.stdout == a.stdout, (g, a)

    for old, new in [
        ("print '(i4)', 17", "print *, missing_scalar(1.0)"),
        ("    print '(i4)', 17", "    real :: p(2,2), v(2)\n    integer :: n\n    call minimize(p,v,n,missing_scalar)"),
        ("function score(x)", "function missing(x)"),
        ("dimension(:), intent(in) :: x", "dimension(:,1), intent(in) :: x"),
        ("real(rk) :: score", "real(16) :: score"),
    ]:
        f.write_text(source.replace(old, new, 1))
        a = run(args.candidate.resolve(), "--check", f)
        assert a.returncode, (old, a)
        if old.startswith("print") or old.startswith("    print"):
            assert b"No supported bundled implementation" in a.stderr, a

    def many(count):
        bits = ["module all_prototypes", "interface"]
        for i in range(count):
            bits.extend([f"subroutine p{i}(x)", "integer, intent(in) :: x", "end subroutine"])
        bits.extend(["end interface", "end module", "program test_capacity", "implicit none", "end program"])
        return "\n".join(bits) + "\n"

    f.write_text(many(365))
    a = run(args.candidate.resolve(), "--check", f)
    assert not a.returncode, a
    f.write_text(many(513))
    a = run(args.candidate.resolve(), "--check", f)
    assert a.returncode and b"prototype count" in a.stderr, a
print("PASS unbound prototypes, vector callback syntax, and table limits")
