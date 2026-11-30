"""Read-only expression temporaries for external vector result functions."""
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
    source, exe = wd / "example.f90", wd / "reference.exe"

    def run(*argv):
        return subprocess.run(argv, cwd=wd, capture_output=True, text=True, timeout=35)

    source.write_text(case)
    checked = run(gnu, "-std=f2018", "-fcheck=all", source, "-o", exe)
    assert checked.returncode == 0, checked
    a, b = run(ff, source), run(exe)
    assert a.returncode == b.returncode == 0 and a.stdout == b.stdout, (a,b)
    assert a.stdout.split() == ["14.0", "4.0"], a
    for bad in (
        case.replace("real(8), intent(in) :: x(:)", "real(8), intent(inout) :: x(:)"),
        case.replace("vector=2.0_8*x", "x=x+1.0_8\n    vector=2.0_8*x"),
        case.replace("copy_twice(a+b)", "copy_twice(copy_twice(a)+b)"),
    ):
        source.write_text(bad)
        a = run(ff, "--check", source)
        assert a.returncode == 1 and "Backtrace" not in a.stderr, a
    source.write_text(case.replace("copy_twice(a+b)", "copy_twice(a+b(:3))"))
    a = run(ff, source)
    assert a.returncode != 0 and "conform" in a.stderr.lower() and "Backtrace" not in a.stderr, a
print("PASS read-only arithmetic, MERGE, PACK, reversed sections, zero length and guard checks")
