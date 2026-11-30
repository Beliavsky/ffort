"""Counted private gather and copyback for legacy explicit-shape arrays."""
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

    path = Path(tmp, "reorder.f90")
    path.write_text(source)
    g = run(args.gnu, "-std=f2018", "-fcheck=all", path, "-o", "gnu")
    assert g.returncode == 0, g
    g, f = run("./gnu"), run(args.candidate, path)
    assert g.returncode == f.returncode == 0 and g.stdout == f.stdout, (g, f)
    assert [float(x) for x in f.stdout.split()] == [
        30, 10, 30, 20, 41, 42, 30, 10, 30, 20, 41, 42, 3, 1, 3, 2, 55, 56
    ], f

    for invalid in ("0", "5"):
        path.write_text(source.replace("idx=[3,1,3,2,55,56]", f"idx=[3,1,{invalid},2,55,56]"))
        g, f = run(args.gnu, "-std=f2018", "-fcheck=all", path, "-o", "gnu"), run(args.candidate, path)
        assert g.returncode == 0, g
        assert run("./gnu").returncode != 0, invalid
        assert f.returncode != 0 and not f.stdout and "bound" in f.stderr.lower(), f

    path.write_text(source.replace("call gather_prefix(4,x,idx)", "call gather_prefix(4,(x),idx)"))
    f = run(args.candidate, "--check", path)
    assert f.returncode != 0, f
