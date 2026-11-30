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
        3,1,7,42,0,-2,4,-99,0.33,0,1,42,-2,-2,-2,-99,
        1,1,1,-99,0.5,0.5,0.5,42,0.5,0.5,0.5,42,1,1,1,-99
    ],f
    for old,new in [
        ("map_range(3,x,-2d0,4d0,y)", "map_range(3,x,-2d0,4d0,x)"),
        ("normalize(3,x)", "normalize(3,(x))"),
    ]:
        path.write_text(source.replace(old,new))
        f=run(args.candidate,"--check",path)
        assert f.returncode != 0, (new,f)
