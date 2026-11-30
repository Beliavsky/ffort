"""Indexed readonly arrays and two disjoint legacy scalar results."""
import argparse
import subprocess
import tempfile
from pathlib import Path

parser = argparse.ArgumentParser()
parser.add_argument("--candidate", required=True)
parser.add_argument("--gnu", required=True)
args = parser.parse_args()
source = Path(__file__).with_name("case.f90").read_text()

with tempfile.TemporaryDirectory() as tmp:
    def run(*argv):
        return subprocess.run(argv, cwd=tmp, capture_output=True, text=True, timeout=60)

    path = Path(tmp, "window.f90")
    path.write_text(source)
    g = run(args.gnu, "-std=f2018", "-fcheck=all", path, "-o", "gnu")
    assert g.returncode == 0, g
    g, f = run("./gnu"), run(args.candidate, path)
    assert g.returncode == f.returncode == 0 and g.stdout == f.stdout, (g, f)
    assert [float(x) for x in f.stdout.split()] == [
        2,3,5,4,1,0,2,4,1,3,99,8,1,12,5,42
    ], f

    path.write_text(source.replace("4d0,10d0,first,last", "4d0,10d0,first,first", 1))
    f = run(args.candidate, "--check", path)
    assert f.returncode != 0, f

    path.write_text(source.replace("[2,4,1,3,99]", "[2,5,1,3,99]"))
    g = run(args.gnu, "-std=f2018", "-fcheck=all", path, "-o", "gnu")
    assert g.returncode == 0, g
    g, f = run("./gnu"), run(args.candidate, path)
    assert g.returncode != 0 and f.returncode != 0 and "bound" in f.stderr.lower(), (g,f)
