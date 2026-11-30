"""Check nested readonly REAL vector and writable INTEGER scalar."""
import argparse
import math
from pathlib import Path
import subprocess
import tempfile

p = argparse.ArgumentParser()
p.add_argument("--candidate", required=True)
p.add_argument("--gnu", required=True)
args = p.parse_args()
fixture = Path(__file__).with_name("normalize.f90").read_text()


def run(*cmd):
    return subprocess.run(cmd, text=True, capture_output=True, timeout=45)


with tempfile.TemporaryDirectory() as tmp:
    source = Path(tmp) / "normalize.f90"
    ref = Path(tmp) / "reference"
    source.write_text(fixture)
    comp = run(args.gnu, "-std=f2018", "-fcheck=all", str(source), "-o", str(ref))
    assert comp.returncode == 0, comp
    g, f = run(str(ref)), run(args.candidate, str(source))
    assert g.returncode == f.returncode == 0, (g, f)
    expected, actual = (list(map(float, x.stdout.split())) for x in (g, f))
    assert len(expected) == len(actual) == 19 and actual[0] == 3
    assert all(math.isclose(a, b, rel_tol=1e-14, abs_tol=1e-14) for a, b in zip(expected, actual))
    for old, new in (
        ("last_peak(n,x,peak)", "last_peak(n,x,(peak))"),
        ("last_peak(n,x,peak)", "last_peak(n,x,n)"),
        ("last_peak(n,x,peak)", "last_peak(n+1,x,peak)"),
        ("p(1:n)=exp", "x(1:n)=exp"),
        ("k=0", "v(1)=7d0\n    k=0"),
        ("normalize(4,a,prob)", "normalize(4,a,a)"),
    ):
        source.write_text(fixture.replace(old, new, 1))
        comp = run(args.candidate, "--check", str(source))
        assert comp.returncode != 0, (old, new, comp)
