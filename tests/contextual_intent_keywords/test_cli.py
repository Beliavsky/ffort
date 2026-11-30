"""Compare INTENT selectors reused as ordinary names and keyword actuals."""
import argparse
from pathlib import Path
import subprocess
import tempfile

p = argparse.ArgumentParser()
p.add_argument("--candidate", required=True)
p.add_argument("--gnu", required=True)
args = p.parse_args()
candidate, compiler = (Path(x).resolve() for x in (args.candidate, args.gnu))
fixture = Path(__file__).with_name("contextual_intent.f90").resolve()

with tempfile.TemporaryDirectory() as tmp:
    exe = Path(tmp) / "reference"

    def run(*cmd):
        return subprocess.run(cmd, cwd=tmp, text=True, capture_output=True, timeout=45)

    ref = run(compiler, "-std=f2018", "-fcheck=all", fixture, "-o", exe)
    assert ref.returncode == 0, ref
    ref, act = run(exe), run(candidate, fixture)
    assert ref.returncode == act.returncode == 0, (ref, act)
    assert ref.stdout.split() == act.stdout.split() == ["14", "4"], (ref, act)
