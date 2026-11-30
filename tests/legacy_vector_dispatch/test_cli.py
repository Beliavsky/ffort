"""Check shape-preserving external vector dispatch without dummy INTENT."""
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

    path = Path(tmp, "choice.f90")
    path.write_text(source)
    g = run(args.gnu, "-std=f2018", "-fcheck=all", path, "-o", "gnu")
    assert g.returncode == 0, g
    g, f = run("./gnu"), run(args.candidate, path)
    assert g.returncode == f.returncode == 0 and g.stdout == f.stdout, (g, f)
    assert [float(x) for x in f.stdout.split()] == [1, 2, 3, -99, 7, 0, 3, -99], f
    for old, new in [
        ("call put_triplet(n,c)", "call put_triplet(problem,c)"),
        ("call put_triplet(n,c)", "call put_triplet(n,(c))"),
        ("else if (problem", "    problem=2\n    else if (problem"),
        ("    c(2:n)=0d0", "    n=1\n    c(2:n)=0d0"),
    ]:
        path.write_text(source.replace(old, new, 1))
        f = run(args.candidate, "--check", path)
        assert f.returncode != 0, (old, new, f)
