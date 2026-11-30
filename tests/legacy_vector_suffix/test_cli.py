"""Explicit-shape suffix association with distinct forwarded scalar outputs."""
import argparse
from pathlib import Path
import subprocess
import tempfile

p = argparse.ArgumentParser()
p.add_argument("--candidate", required=True)
p.add_argument("--gnu", required=True)
args = p.parse_args()
fixture = Path(__file__).with_name("bracket.f90").read_text()


def run(*cmd):
    return subprocess.run(cmd, text=True, capture_output=True, timeout=45)


with tempfile.TemporaryDirectory() as tmp:
    source = Path(tmp) / "bracket.f90"
    exe = Path(tmp) / "reference"
    source.write_text(fixture)
    ref = run(args.gnu, "-std=f2018", "-fcheck=all", str(source), "-o", str(exe))
    assert ref.returncode == 0, ref
    ref, act = run(str(exe)), run(args.candidate, str(source))
    assert ref.returncode == act.returncode == 0, (ref, act)
    assert list(map(int, ref.stdout.split())) == list(map(int, act.stdout.split()))
    nested = "n+1-guess,x(guess),val,lo,hi"
    assert nested in fixture
    for name, replacement, text in [
        ("alias", "n+1-guess,x(guess),val,lo,lo", ""),
        ("expression", "n+1-guess,x(guess),val,(lo),hi", ""),
        ("invalid start", "n+1-guess,x(n+1),val,lo,hi", "bounds"),
        ("invalid length", "n+2-guess,x(guess),val,lo,hi", "fewer elements"),
    ]:
        source.write_text(fixture.replace(nested, replacement))
        rejected = run(args.candidate, str(source))
        assert rejected.returncode != 0 and not rejected.stdout.strip(), (name, rejected)
        assert text in (rejected.stdout+rejected.stderr).lower(), (name, rejected)
