"""Check checked writable scalar dispatch without dummy INTENT."""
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

    path = Path(tmp, "choose_integer.f90")
    path.write_text(source)
    g = run(args.gnu, "-std=f2018", "-fcheck=all", path, "-o", "gnu")
    assert g.returncode == 0, g
    g, f = run("./gnu"), run(args.candidate, path)
    assert g.returncode == f.returncode == 0 and g.stdout == f.stdout, (g, f)
    assert [int(x) for x in f.stdout.split()] == [1, 7, 2, 9], f
    for old, new in [
        ("call set_seven(value)", "call set_seven(problem)"),
        ("call set_seven(value)", "call set_seven((value))"),
        ("else if (problem", "    problem=2\n    else if (problem"),
        ("    value=7", "    value=value+7"),
    ]:
        path.write_text(source.replace(old, new, 1))
        f = run(args.candidate, "--check", path)
        assert f.returncode != 0, (old, new, f)
