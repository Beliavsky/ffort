"""Check bounded mixed-kind writable arrays and nested readonly lookup."""
import argparse
from pathlib import Path
import subprocess
import tempfile

p = argparse.ArgumentParser()
p.add_argument("--candidate", required=True)
p.add_argument("--gnu", required=True)
args = p.parse_args()
fixture = Path(__file__).with_name("indexes.f90").read_text()


def run(*cmd):
    return subprocess.run(cmd, text=True, capture_output=True, timeout=45)


with tempfile.TemporaryDirectory() as tmp:
    source = Path(tmp) / "index.f90"
    exe = Path(tmp) / "reference"
    source.write_text(fixture)
    ref = run(args.gnu, "-std=f2018", "-fcheck=all", str(source), "-o", str(exe))
    assert ref.returncode == 0, ref
    ref, act = run(str(exe)), run(args.candidate, str(source))
    assert ref.returncode == act.returncode == 0, (ref, act)
    assert list(map(float, ref.stdout.split())) == list(map(float, act.stdout.split()))
    for old, new in (
        ("value,left,hit,right)", "value,left,hit,hit)"),
        ("value,left,hit,right)", "value,left,(hit),right)"),
        ("n,data,order,value,left", "n,(data),order,value,left"),
        ("    left=0", "    order(1)=1\n    left=0"),
        ("    n=5", "    n=7"),
    ):
        source.write_text(fixture.replace(old,new,1))
        act = run(args.candidate, str(source))
        assert act.returncode != 0 and not act.stdout, (old, new, act)
