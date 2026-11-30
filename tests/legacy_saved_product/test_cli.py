"""Checked SAVE state and section updates across direct-product calls."""
import argparse
from pathlib import Path
import subprocess
import tempfile

p = argparse.ArgumentParser()
p.add_argument("--candidate", required=True)
p.add_argument("--gnu", required=True)
args = p.parse_args()
fixture = Path(__file__).with_name("product.f90").read_text()


def run(*cmd):
    return subprocess.run(cmd, text=True, capture_output=True, timeout=45)


with tempfile.TemporaryDirectory() as tmp:
    source = Path(tmp) / "product.f90"
    exe = Path(tmp) / "reference"
    source.write_text(fixture)
    ref = run(args.gnu, "-std=f2018", "-fcheck=all", str(source), "-o", str(exe))
    assert ref.returncode == 0, ref
    ref, act = run(str(exe)), run(args.candidate, str(source))
    assert ref.returncode == act.returncode == 0, (ref, act)
    assert list(map(float, ref.stdout.split())) == list(map(float, act.stdout.split()))
    for mutated in (
        fixture.replace("    if(n<1)", "    n=0\n    if(n<1)"),
        fixture.replace("call weight_step(1,2,a,2,6,weights)", "call weight_step(1,2,a,2,6,a)", 1),
        fixture.replace("call weight_step(1,2,a,2,6,weights)", "call weight_step(1,2,a,2,6,(weights))", 1),
        fixture.replace("call weight_step(1,2,a,2,6,weights)", "call weight_step(1,2,a,2,8,weights)", 1),
        fixture.replace("call weight_step(1,2,a,2,6,weights)", "call weight_step(2,2,a,2,6,weights)", 1),
    ):
        source.write_text(mutated)
        act = run(args.candidate, str(source))
        assert act.returncode != 0 and not act.stdout, act
