"""Checked readonly paired-vector statistics with private work arrays."""
import argparse
from pathlib import Path
import subprocess
import tempfile

p = argparse.ArgumentParser()
p.add_argument("--candidate", required=True)
p.add_argument("--gnu", required=True)
args = p.parse_args()
fixture = Path(__file__).with_name("statistics.f90").read_text()


def run(*cmd):
    return subprocess.run(cmd, text=True, capture_output=True, timeout=45)


with tempfile.TemporaryDirectory() as tmp:
    source = Path(tmp) / "pair.f90"
    exe = Path(tmp) / "reference"
    source.write_text(fixture)
    ref = run(args.gnu, "-std=f2018", "-fcheck=all", str(source), "-o", str(exe))
    assert ref.returncode == 0, ref
    ref, act = run(str(exe)), run(args.candidate, str(source))
    assert ref.returncode == act.returncode == 0, (ref, act)
    assert list(map(float, ref.stdout.split())) == list(map(float, act.stdout.split())) == [2.0,2.0,0.0]
    for mutated in (
        fixture.replace("average(n,a,ca)", "average(n,a,(ca))"),
        fixture.replace("centered_product(3,a,b,value)", "centered_product(3,a,b,a(1))", 1),
        fixture.replace("    mu=sum", "    z(1)=42d0\n    mu=sum"),
        fixture.replace("    da=a-ca", "    a=a-ca\n    da=a"),
        fixture.replace("centered_product(3,a,b,value)", "centered_product(5,a,b,value)", 1),
    ):
        source.write_text(mutated)
        act = run(args.candidate, str(source))
        assert act.returncode != 0 and not act.stdout, act
