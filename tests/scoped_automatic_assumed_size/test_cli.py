"""Pass finite automatic scratch vectors to assumed-size dummies."""
import argparse
from pathlib import Path
import subprocess
import tempfile

parser = argparse.ArgumentParser()
parser.add_argument("--candidate", required=True)
parser.add_argument("--gnu", required=True)
args = parser.parse_args()
source = Path(__file__).with_name("automatic.f90").read_text()

with tempfile.TemporaryDirectory() as tmp:
    def run(*cmd):
        return subprocess.run(cmd, cwd=tmp, text=True, capture_output=True, timeout=45)

    fixture = Path(tmp, "automatic.f90")
    fixture.write_text(source)
    result = run(args.gnu, "-std=f2018", "-fcheck=all", "automatic.f90", "-o", "ref")
    assert result.returncode == 0, result
    for cmd in [("./ref",), (args.candidate, "automatic.f90")]:
        result = run(*cmd)
        assert result.returncode == 0 and list(map(float, result.stdout.split())) == [-79, -267], result
    for expression in ["(work)", "work(1:2)"]:
        fixture.write_text(source.replace("call fill(n,work)", f"call fill(n,{expression})"))
        result = run(args.candidate, "automatic.f90")
        assert result.returncode != 0 and not result.stdout, result
    fixture.write_text(source.replace("call fill(n,work)", "call fill(n+2,work)"))
    result = run(args.candidate, "automatic.f90")
    assert result.returncode != 0 and not result.stdout and "bound" in result.stderr.lower(), result
