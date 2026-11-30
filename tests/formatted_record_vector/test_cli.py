"""Whole readonly record WRITE, including empty and format reversion."""
import argparse
import subprocess
import tempfile
from pathlib import Path

parse = argparse.ArgumentParser()
parse.add_argument("--candidate", required=True)
parse.add_argument("--gnu", required=True)
args = parse.parse_args()
source = Path(__file__).with_name("case.f90").read_text()

with tempfile.TemporaryDirectory() as tmp:
    def run(*argv):
        return subprocess.run(argv, cwd=tmp, capture_output=True, text=True, timeout=60)

    path = Path(tmp, "dates.f90")
    path.write_text(source)
    g = run(args.gnu, "-std=f2018", "-fcheck=all", path, "-o", "gnu")
    assert g.returncode == 0, g
    g, f = run("./gnu"), run(args.candidate, path)
    assert g.returncode == f.returncode == 0 and g.stdout == f.stdout, (g, f)
    lines = f.stdout.splitlines()
    assert lines[:2] == ["two: n=2 02/02/1901 03/03/1902", "empty: n=0"]
    assert len(lines) == 4 and len(lines[2]) == 1110 and lines[3] == " 06/18/2001"

    path.write_text(source.replace("call write_vector(small,'two')", "call write_vector(small,'two',55)"))
    f = run(args.candidate, path)
    assert f.returncode != 0 and not f.stdout and "standard output" in f.stderr, f

    path.write_text(source.replace("100(1x,2(i2.2", "100(1x,2(a2"))
    f = run(args.candidate, path)
    assert f.returncode != 0 and not f.stdout and "format" in f.stderr.lower(), f
