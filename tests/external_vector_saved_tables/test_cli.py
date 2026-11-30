"""Private SAVE cells and contiguous sections in external vector functions."""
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
    a,b = run(ff, source), run(exe)
    assert a.returncode == b.returncode == 0 and a.stdout == b.stdout, (a,b)
    assert a.stdout.split() == ["34", "47"], a
    for bad in (
        case.replace("    integer, save :: memo(2)", "    integer, save :: memo(2)=[0,0]"),
        case.replace("    real, save :: data(4)", "    real, save, target :: data(4)"),
        case.replace("        data(2:4)=local", "        data(2:4:2)=local(:2)"),
        case.replace("function compute(x)\n    implicit", "pure function compute(x)\n    implicit"),
    ):
        source.write_text(bad)
        a = run(ff, "--check", source)
        assert a.returncode == 1 and "Backtrace" not in a.stderr, a
    source.write_text(case.replace("        memo(2)=0\n", ""))
    a = run(ff, source)
    assert a.returncode != 0 and "uninitialized" in a.stderr.lower() and "Backtrace" not in a.stderr, a
print("PASS persistent private scalar, cell and section stores; ownership, initialization and purity guards")
