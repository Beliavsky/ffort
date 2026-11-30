"""Check seeded prefix forwarding into oversized automatic scratch."""
import argparse
import math
from pathlib import Path
import subprocess
import tempfile

p = argparse.ArgumentParser()
p.add_argument("--candidate", required=True)
p.add_argument("--gnu", required=True)
args = p.parse_args()
fixture = Path(__file__).with_name("draw.f90").read_text()


def run(*cmd):
    return subprocess.run(cmd, text=True, capture_output=True, timeout=45)


with tempfile.TemporaryDirectory() as tmp:
    source = Path(tmp) / "draw.f90"
    exe = Path(tmp) / "reference"
    source.write_text(fixture)
    ref = run(args.gnu, "-std=f2018", "-fcheck=all", str(source), "-o", str(exe))
    assert ref.returncode == 0, ref
    ref, act = run(str(exe)), run(args.candidate, str(source))
    assert ref.returncode == act.returncode == 0, (ref, act)
    a, b = (list(map(float, proc.stdout.split())) for proc in (ref, act))
    assert len(a) == len(b) == 12 and a[0] == b[0] == 11 and a[6] == b[6] == 14
    assert all(math.isclose(x, y, rel_tol=1e-14, abs_tol=1e-14) for x, y in zip(a,b))
    for old, new in (
        ("steps(n,seed,work)", "steps(n+2,seed,work)"),
        ("steps(n,seed,work)", "steps(n,(seed),work)"),
        ("steps(n,seed,work)", "steps(n,seed,(work))"),
        ("step(seed)\n        x", "step((seed))\n        x"),
        ("steps(n,seed,work)", "steps(n,seed,x)"),
    ):
        source.write_text(fixture.replace(old,new,1))
        act = run(args.candidate, str(source))
        assert act.returncode != 0 and not act.stdout, (old, new, act)
