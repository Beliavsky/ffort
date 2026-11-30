"""Read-only forwarding through two omitted-INTENT procedures."""
import argparse
from pathlib import Path
import subprocess
import tempfile

parser = argparse.ArgumentParser()
parser.add_argument("--candidate", required=True)
parser.add_argument("--gnu", required=True)
args = parser.parse_args()
source = Path(__file__).with_name("relay.f90").read_text()

with tempfile.TemporaryDirectory() as tmp:
    def run(*cmd):
        return subprocess.run(cmd, cwd=tmp, text=True, capture_output=True, timeout=45)

    fixture = Path(tmp, "relay.f90")
    fixture.write_text(source)
    result = run(args.gnu, "-std=f2018", "-fcheck=all", "relay.f90", "-o", "ref")
    assert result.returncode == 0, result
    for cmd in [("./ref",), (args.candidate, "relay.f90")]:
        result = run(*cmd)
        assert result.returncode == 0 and list(map(float, result.stdout.split())) == [20, 2, 3, 4], result
    for change in ["y(1)=42d0", "call change(y(1))"]:
        fixture.write_text(source.replace("    answer=0d0", "    "+change+"\n    answer=0d0", 1))
        result = run(args.candidate, "relay.f90")
        assert result.returncode != 0 and not result.stdout, (change, result)
