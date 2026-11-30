"""Check absent-only optional outputs in an exact external generic."""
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
        return subprocess.run(argv, cwd=wd, capture_output=True, text=True, timeout=30)

    source.write_text(case)
    checked = run(gnu, "-std=f2018", "-fcheck=all", source, "-o", exe)
    assert checked.returncode == 0, checked
    a,b = run(ff, source), run(exe)
    assert a.returncode == b.returncode == 0 and a.stdout == b.stdout, (a,b)
    assert a.stdout.split() == ["8.0","12.0"], a
    for bad in (
        case.replace("b=calc(a)", "b=calc(a,out=b)"),
        case.replace("calc(n=4.)", "calc(n=4.,out=a(1))"),
        case.replace("real, optional, intent(out) :: out", "real, intent(out) :: out"),
        case.replace("real, optional, intent(out) :: out", "real, optional, intent(inout) :: out"),
    ):
        source.write_text(bad)
        a = run(ff, "--check", source)
        assert a.returncode == 1 and "Backtrace" not in a.stderr, a
    source.write_text(case.replace("if (present(out)) out=n", "out=n", 1))
    a = run(ff, source)
    assert a.returncode != 0 and "absent" in a.stderr.lower() and "Backtrace" not in a.stderr, a
print("PASS omitted optional scalar and vector outputs, presence tests, and no writable actual")
