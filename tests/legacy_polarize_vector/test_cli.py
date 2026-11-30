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
        0,4,5,-33,3,0,0,-44,3,4,5,-33,0,0,0,-44,
        3,4,5,91,0,0,0,92,3,4,5,-33,0,0,0,-44
    ],f
    for new in [
        "split_direction(3,a,d,crosswise,crosswise)",
        "split_direction(3,a,d,crosswise,a)"
    ]:
        path.write_text(source.replace("split_direction(3,a,d,crosswise,along)",new))
        f=run(args.candidate,"--check",path)
        assert f.returncode != 0,(new,f)
