"""Bounded readonly scalar use from an assumed-size REAL array."""
import argparse
from pathlib import Path
import subprocess
import tempfile

p = argparse.ArgumentParser()
p.add_argument("--candidate", required=True)
p.add_argument("--gnu", required=True)
args = p.parse_args()
fixture = Path(__file__).with_name("peek.f90").read_text()


def run(*cmd):
    return subprocess.run(cmd, text=True, capture_output=True, timeout=45)


with tempfile.TemporaryDirectory() as tmp:
    source = Path(tmp) / "peek.f90"
    exe = Path(tmp) / "reference"
    source.write_text(fixture)
    ref = run(args.gnu, "-std=f2018", "-fcheck=all", str(source), "-o", str(exe))
    assert ref.returncode == 0, ref
    ref, act = run(str(exe)), run(args.candidate, str(source))
    assert ref.returncode == act.returncode == 0, (ref, act)
    assert [line.strip() for line in ref.stdout.splitlines()] == [line.strip() for line in act.stdout.splitlines()]
    for old, new in (
        ("    if(value<0d0)", "    value=0d0\n    if(value<0d0)"),
        ("call diagnose(values(1))", "call diagnose(values(6))"),
        ("call pick(2,values,indexes,chosen)", "call pick(2,values,indexes,indexes(1))"),
        ("call pick(2,values,indexes,chosen)", "call pick(2,values,indexes,(chosen))"),
    ):
        source.write_text(fixture.replace(old,new,1))
        act = run(args.candidate, str(source))
        assert act.returncode != 0 and not act.stdout, (old, new, act)
