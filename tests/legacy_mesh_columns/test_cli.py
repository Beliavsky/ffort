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

    path = Path(tmp, "test.f90")
    path.write_text(source)
    g = run(args.gnu, "-std=f2018", "-fcheck=all", path, "-o", "gnu")
    assert g.returncode == 0, g
    g, f = run("./gnu"), run(args.candidate, path)
    assert g.returncode == f.returncode == 0 and g.stdout == f.stdout, (g, f)
    assert [float(x) for x in f.stdout.split()] == [
        -2,0,3,-2,0,3,-77,-77,-77,17,17,17,25,25,25,-99,-99,-99
    ]*2, f
    for old,new in [
        ("fill_grid(3,2,x,y,gx,gy)", "fill_grid(3,2,x,y,gx,gx)"),
        ("fill_grid(3,2,x,y,gx,gy)", "fill_grid(3,2,x,y,x,gy)"),
        ("fill_grid(3,2,x,y,gx,gy)", "fill_grid(3,2,x,y,gx,(gy))"),
    ]:
        path.write_text(source.replace(old,new))
        f = run(args.candidate,"--check",path)
        assert f.returncode != 0, (new,f)
