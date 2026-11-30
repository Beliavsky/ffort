"""Check offset, extent, scalar results, and sign-preserving dirty copyback."""
import argparse
import math
from pathlib import Path
import subprocess
import tempfile

p = argparse.ArgumentParser()
p.add_argument("--candidate", required=True)
p.add_argument("--gnu", required=True)
args = p.parse_args()
fixture = Path(__file__).with_name("tail.f90").read_text()


def run(*cmd):
    return subprocess.run(cmd, text=True, capture_output=True, timeout=45)


with tempfile.TemporaryDirectory() as tmp:
    source = Path(tmp) / "tail.f90"
    ref = Path(tmp) / "reference"
    source.write_text(fixture)
    compiled = run(args.gnu, "-std=f2018", "-fcheck=all", str(source), "-o", str(ref))
    assert compiled.returncode == 0, compiled
    g, f = run(str(ref)), run(args.candidate, str(source))
    assert g.returncode == f.returncode == 0, (g, f)
    a, b = (list(map(float, proc.stdout.split())) for proc in (g, f))
    assert len(a) == len(b) == 29 and a == b, (a, b)
    for start, sign in ((2, -1), (11, 1)):
        assert all(math.copysign(1,x) == math.copysign(1,y) == sign
                   for x,y in zip(a[start:start+4], b[start:start+4]))
    for old, new in (
        ("partition(width,a(base),l,r)", "partition(width,(a(base)),l,r)"),
        ("partition(width,a(base),l,r)", "partition(width,a(base),l,l)"),
        ("partition(width,a(base),l,r)", "partition(width,a(base),width,r)"),
        ("partition(width,a(base),l,r)", "partition(width,a(base),l,(r))"),
        ("partition(width,a(base),l,r)", "partition(width,a(l),l,r)"),
        ("base=3", "base=9"),
        ("width=n-4", "width=n"),
    ):
        source.write_text(fixture.replace(old,new,1))
        f = run(args.candidate,str(source))
        assert f.returncode != 0 and not f.stdout, (old,new,f)
