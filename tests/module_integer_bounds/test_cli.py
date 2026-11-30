"""Verify automatic array bounds use a fresh saved module value on every call."""
import argparse
from pathlib import Path
import subprocess
import tempfile

p = argparse.ArgumentParser()
p.add_argument("--candidate", required=True)
p.add_argument("--gnu", required=True)
args = p.parse_args()
candidate, compiler = (Path(x).resolve() for x in (args.candidate, args.gnu))
fixture = Path(__file__).with_name("module_integer_bound.f90").read_text()

with tempfile.TemporaryDirectory() as tmp:
    source = Path(tmp) / "bound.f90"
    exe = Path(tmp) / "reference"

    def run(*cmd):
        return subprocess.run(cmd, cwd=tmp, capture_output=True, text=True, timeout=45)

    for variant, expected in (
        (fixture, ["3", "15", "5", "25"]),
        (fixture.replace("work(ncol)", "work(-1:2*ncol-2)"), ["6", "30", "10", "50"]),
        (fixture.replace("startup(3)", "startup(0)"), ["0", "0", "5", "25"]),
    ):
        source.write_text(variant)
        ref = run(compiler, "-std=f2018", "-fcheck=all", source, "-o", exe)
        assert ref.returncode == 0, ref
        ref, act = run(exe), run(candidate, source)
        assert ref.returncode == act.returncode == 0, (ref, act)
        assert ref.stdout.split() == act.stdout.split() == expected, (ref, act)

    source.write_text(fixture.replace("  call startup(3)\n", ""))
    act = run(candidate, source)
    assert act.returncode != 0 and not act.stdout and "uninitialized" in act.stderr.lower(), act
