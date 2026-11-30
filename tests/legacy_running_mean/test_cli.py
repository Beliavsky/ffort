"""Checked REAL(8) input prefix and shifted output prefix of a legacy routine."""
import argparse
from pathlib import Path
import subprocess
import tempfile

parser = argparse.ArgumentParser()
parser.add_argument("--candidate", required=True, type=lambda x: Path(x).resolve())
parser.add_argument("--gnu", required=True, type=lambda x: Path(x).resolve())
args = parser.parse_args()
case = Path(__file__).resolve().with_name("case.f90")

with tempfile.TemporaryDirectory() as root:
    wd = Path(root)
    exe = wd / "ref"

    def run(*argv):
        return subprocess.run(argv, cwd=wd, text=True, capture_output=True, timeout=30)

    build = run(args.gnu, "-std=f2018", "-pedantic-errors", "-fcheck=all", case, "-o", exe)
    assert build.returncode == 0, build
    gnu, ffort = run(exe), run(args.candidate, case)
    assert gnu.returncode == ffort.returncode == 0, (gnu, ffort)
    assert gnu.stdout.split() == ffort.stdout.split() == "0 2 3 5 -99 0 2 2 4 9 -90".split(), (gnu, ffort)
    print("PASS: running mean, empty input, preserved tails")
    text = case.read_text()
    for label, old, new in [
        ("short input", "x(4), y(5)", "x(2), y(5)"),
        ("short output", "x(4), y(5)", "x(4), y(3)"),
        ("extent overflow", "call running_mean(3", "call running_mean(2147483647"),
        ("input modification", "    y(1)=0d0", "    x(1)=1d0\n    y(1)=0d0"),
        ("extent modification", "    y(1)=0d0", "    n=1\n    y(1)=0d0"),
    ]:
        changed = wd / "negative.f90"
        edit = text.replace(old, new)
        if label == "short input":
            edit = edit.replace("[2d0,4d0,9d0,-90d0]", "[2d0,4d0]")
        if label == "short output":
            edit = edit.replace("    y(5)=-99d0\n", "")
        changed.write_text(edit)
        result = run(args.candidate, changed)
        assert result.returncode != 0 and not result.stdout, (label, result)
        print("PASS:", label)
