"""Check scoped explicit-shape solves and a value-only RHS snapshot."""
import argparse
from pathlib import Path
import subprocess
import tempfile

parser = argparse.ArgumentParser()
parser.add_argument("--candidate", required=True)
parser.add_argument("--gnu", required=True)
args = parser.parse_args()
source = Path(__file__).with_name("solve.f90").read_text()

with tempfile.TemporaryDirectory() as tmp:
    def run(*cmd):
        return subprocess.run(cmd, cwd=tmp, text=True, capture_output=True, timeout=45)

    fixture = Path(tmp, "solve.f90")
    fixture.write_text(source)
    result = run(args.gnu, "-std=f2018", "-fcheck=all", "solve.f90", "-o", "ref")
    assert result.returncode == 0, result
    for cmd in [("./ref",), (args.candidate, "solve.f90")]:
        result = run(*cmd)
        assert result.returncode == 0 and list(map(float, result.stdout.split())) == [2, 3], result
    for old, new in [
        ("solve_upper(n,a,(x),x)", "solve_upper(n,a,x,x)"),
        ("solve_factorized(n,a,rhs,x)", "solve_factorized(n,a,rhs,(x))"),
        ("solve_factorized(n,a,rhs,x)", "solve_factorized(n,a,rhs,rhs)"),
    ]:
        fixture.write_text(source.replace(old, new, 1))
        result = run(args.candidate, "solve.f90")
        assert result.returncode != 0 and not result.stdout, (old, new, result)
