"""Explicit-shape standalone factorization with an active module caller."""
import argparse
import math
from pathlib import Path
import subprocess
import tempfile

parser = argparse.ArgumentParser()
parser.add_argument("--candidate", required=True)
parser.add_argument("--gnu", required=True)
args = parser.parse_args()
source = Path(__file__).with_name("factor.f90").read_text()


with tempfile.TemporaryDirectory() as tmp:
    def run(*cmd):
        return subprocess.run(cmd, cwd=tmp, text=True, capture_output=True, timeout=45)

    fixture = Path(tmp, "factor.f90")
    fixture.write_text(source)
    result = run(args.gnu, "-std=f2018", "-fcheck=all", "factor.f90", "-o", "ref")
    assert result.returncode == 0, result
    for cmd in [("./ref",), (args.candidate, "factor.f90")]:
        result = run(*cmd)
        assert result.returncode == 0, result
        values = [float(v) for v in result.stdout.split()]
        expected = [0, 2, 1, 0, math.sqrt(2), 1]
        assert len(values) == len(expected) and all(
            abs(a - b) < 1e-12 for a, b in zip(values, expected)
        ), result
    for replacement in ("factor(n,work,work,flag)", "factor(n,a,(work),flag)", "factor(n,a,work,n)"):
        fixture.write_text(source.replace("factor(n,a,work,flag)", replacement, 1))
        result = run(args.candidate, "factor.f90")
        assert result.returncode != 0 and not result.stdout, (replacement, result)
