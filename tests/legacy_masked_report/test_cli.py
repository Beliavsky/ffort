"""Read-only legacy vector reporting with independently counted arrays."""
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

    path = Path(tmp, "report.f90")
    path.write_text(source)
    g = run(args.gnu, "-std=f2018", "-fcheck=all", path, "-o", "gnu")
    assert g.returncode == 0, g
    g, f = run("./gnu"), run(args.candidate, path)
    assert g.returncode == f.returncode == 0 and g.stdout == f.stdout, (g, f)
    assert [line.split() for line in f.stdout.splitlines()] == [
        ["show"], ["1","3","12.0000"], ["2","1","8.00000"], ["3","3","12.0000"], ["empty"]
    ], f
    path.write_text(source.replace("ids=[3,1,3,2,99]", "ids=[3,5,3,2,99]"))
    g = run(args.gnu, "-std=f2018", "-fcheck=all", path, "-o", "gnu")
    assert g.returncode == 0, g
    g, f = run("./gnu"), run(args.candidate, path)
    assert g.returncode != 0 and f.returncode != 0 and "bound" in f.stderr.lower(), (g, f)
