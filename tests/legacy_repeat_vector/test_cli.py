"""Repeat each element into a checked product-sized rank-one output."""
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
    assert gnu.stdout.split() == ffort.stdout.split() == "1 1 5 5 8 8 -99 1 1 5 5 8 8 -99".split(), (gnu, ffort)
    print("PASS: replicated output, zero repeats, and preserved tail")
    text = case.read_text()
    reversed_order = wd / "reversed.f90"
    reversed_order.write_text(text.replace("y(m*n)", "y(n*m)"))
    ff = run(args.candidate, reversed_order)
    assert ff.returncode == 0 and ff.stdout.split() == gnu.stdout.split(), ff
    print("PASS: either ordering of the two extent factors")
    for label, old, new in [
        ("short output", "replicate(3,x,2,y)", "replicate(3,x,3,y)"),
        ("extent overflow", "replicate(3,x,2,y)", "replicate(3,x,2147483647,y)"),
        ("input modification", "    do i=1,n", "    x(1)=0d0\n    do i=1,n"),
        ("factor modification", "    do i=1,n", "    m=1\n    do i=1,n"),
        ("output aliases input", "replicate(3,x,2,y)", "replicate(3,x,2,x)"),
    ]:
        changed = wd / "negative.f90"
        changed.write_text(text.replace(old, new))
        result = run(args.candidate, changed)
        assert result.returncode != 0 and not result.stdout, (label, result)
        print("PASS:", label)
