"""Checked shifted REAL(8) workspace, including definition of a spare cell."""
import argparse
from pathlib import Path
import subprocess
import tempfile

p = argparse.ArgumentParser()
p.add_argument("--candidate", required=True, type=lambda x: Path(x).resolve())
p.add_argument("--gnu", required=True, type=lambda x: Path(x).resolve())
args = p.parse_args()
case = Path(__file__).resolve().with_name("case.f90")

with tempfile.TemporaryDirectory() as root:
    wd = Path(root)
    exe = wd / "ref"

    def run(*argv):
        return subprocess.run(argv, cwd=wd, text=True, capture_output=True, timeout=30)

    def compare(src, expected, code=0):
        build = run(args.gnu, "-std=f2018", "-pedantic-errors", "-fcheck=all", src, "-o", exe)
        assert build.returncode == 0, build
        gnu, ffort = run(exe), run(args.candidate, src)
        assert gnu.returncode == ffort.returncode == code, (gnu, ffort)
        assert gnu.stdout.split() == ffort.stdout.split() == expected.split(), (gnu, ffort)

    compare(case, "10 15 20 30 -99 5 15 35 -99")
    print("PASS: insert in middle, into an empty prefix, and at the end")
    source = case.read_text()
    invalid = wd / "invalid.f90"
    invalid.write_text(source.replace("3,a,2,15d0", "3,a,8,15d0"))
    compare(invalid, "Invalid position: 8", 1)
    print("PASS: procedure retains its own invalid-position check")
    for label, replacement, old in [
        ("short array", "3,a(1:3),2,15d0", "3,a,2,15d0"),
        ("extent overflow", "2147483647,a,2,15d0", "3,a,2,15d0"),
        ("extent mutation", "    n=0\n    a(pos)=value", "    a(pos)=value"),
        ("position mutation", "    pos=1\n    a(pos)=value", "    a(pos)=value"),
        ("value mutation", "    value=0d0\n    a(pos)=value", "    a(pos)=value"),
    ]:
        changed = wd / "negative.f90"
        changed.write_text(source.replace(old, replacement))
        r = run(args.candidate, changed)
        assert r.returncode != 0 and not r.stdout, (label, r)
        print("PASS:", label)
