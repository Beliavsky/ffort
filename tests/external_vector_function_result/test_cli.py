"""Compare bounded external vector results against gfortran."""
import argparse
from pathlib import Path
import subprocess
import tempfile

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("--candidate", required=True, type=Path)
parser.add_argument("--gnu", required=True, type=Path)
args = parser.parse_args()
ff, gnu = args.candidate.resolve(), args.gnu.resolve()
case = Path(__file__).with_name("case.f90").read_text()
with tempfile.TemporaryDirectory() as tmp:
    wd = Path(tmp)
    f, exe = wd / "example.f90", wd / "reference.exe"

    def run(*argv):
        return subprocess.run(argv, cwd=wd, capture_output=True, text=True, timeout=40)

    unnamed = (case.replace("interface change", "interface")
               .replace("only: change\n", "only: change_s, change_v\n")
               .replace("change(x", "change_v(x").replace("change(empty", "change_v(empty")
               .replace("change(5", "change_s(5"))
    for src in (
        case, unnamed,
        case.replace("real, intent", "real(8), intent")
            .replace("real ::", "real(8) ::")
            .replace("change(5.0)", "change(5.0_8)"),
    ):
        f.write_text(src)
        built = run(gnu, "-std=f2018", "-fcheck=all", f, "-o", exe)
        assert built.returncode == 0, built
        a, b = run(ff, f), run(exe)
        assert a.returncode == b.returncode == 0 and a.stdout == b.stdout, (a,b)
        assert a.stdout.split() == ["8.","4."], a

    multiple = Path(__file__).with_name("multi.f90").read_text()
    f.write_text(multiple)
    built = run(gnu, "-std=f2018", "-fcheck=all", f, "-o", exe)
    assert built.returncode == 0, built
    a, b = run(ff, f), run(exe)
    assert a.returncode == b.returncode == 0 and a.stdout == b.stdout, (a,b)
    assert a.stdout.split() == ["12","23","34"], a

    for bad in (
        multiple.replace("combine(size(y))", "combine(size(x))", 1),
        case.replace("real :: change_v(size(x))", "real :: change_v(size(x)+1)", 1),
        case.replace("real, intent(in) :: x(:)", "real, intent(inout) :: x(:)"),
        case.replace("change_v=x*2.0", "x=3.0\n  change_v=x*2.0"),
        case.replace("use interfaces, only: change", ""),
        case.replace("  real :: change_v(size(x))\n  change_v", "  real :: change_v(2)\n  change_v"),
    ):
        f.write_text(bad)
        denied = run(ff, "--check", f)
        assert denied.returncode == 1 and "Backtrace" not in denied.stderr, denied
print("PASS rank-one external result with exact input descriptor extent; reverse stride, zero extent and exact interface")
