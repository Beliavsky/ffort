"""Verify a closed external vector call without broad effect admission."""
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
    f, exe = wd / "case.f90", wd / "reference.exe"

    def run(*argv):
        return subprocess.run(argv, cwd=wd, capture_output=True, text=True, timeout=35)

    f.write_text(case)
    checked = run(gnu, "-std=f2018", "-fcheck=all", "-ffpe-trap=invalid,zero,overflow", f, "-o", exe)
    assert checked.returncode == 0, checked
    a, b = run(ff, f), run(exe)
    assert a.returncode == b.returncode == 0 and a.stdout == b.stdout, (a,b)
    assert a.stdout.split() == ["0.00000","4.00000","6.69315","0.00000"], a
    # The nonelemental vector function and its full arguments are evaluated,
    # even though only positive positions of the returned vector are stored.
    f.write_text(case.replace("compute(x+1.0_8)", "compute(x)"))
    a = run(ff, f)
    assert a.returncode != 0 and "must be positive" in a.stdout, a
    for bad in (
        case.replace("    vector=2.0_8*x","    print *, 'side effect'\n    vector=2.0_8*x"),
        case.replace("            error stop 1","            return"),
        case.replace("    vector=2.0_8*x","    call random_number(vector)"),
        case.replace("    vector=2.0_8*x","    vector=2.0_8*x\n    tally=tally+1")
            .replace("    real(8) :: vector(size(x))\n    call assert_ok","    real(8) :: vector(size(x))\n    integer, save :: tally=0\n    call assert_ok"),
    ):
        f.write_text(bad)
        a = run(ff, "--check", f)
        assert a.returncode == 1 and "Backtrace" not in a.stderr, a
print("PASS closed vector WHERE calls, active elemental LOG, and rejection of observable effects")
