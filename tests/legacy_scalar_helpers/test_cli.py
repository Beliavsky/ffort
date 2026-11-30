"""A tested value-only external helper in a counted explicit vector fill."""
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

    path = Path(tmp, "helper.f90")
    path.write_text(source)
    g = run(args.gnu, "-std=f2018", "-fcheck=all", path, "-o", "gnu")
    assert g.returncode == 0, g
    g, f = run("./gnu"), run(args.candidate, path)
    assert g.returncode == f.returncode == 0 and g.stdout == f.stdout, (g, f)
    assert [float(x) for x in f.stdout.split()] == [8,-10,12,-99,-99]*2, f

    for old, new in [
        ("    sign_for_slot = 1d0", "    i=2\n    sign_for_slot = 1d0"),
        ("    twice = 2d0*z", "    z=z+1d0\n    twice = 2d0*z"),
        ("    weight = twice(temp)", "    n=0\n    weight = twice(temp)"),
    ]:
        assert old in source
        path.write_text(source.replace(old, new, 1))
        f = run(args.candidate, "--check", path)
        assert f.returncode != 0, (new, f)
