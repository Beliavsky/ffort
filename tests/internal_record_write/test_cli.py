"""Differential and guard tests for formatted records written to CHARACTER results."""
import argparse
from pathlib import Path
import subprocess
import tempfile

p = argparse.ArgumentParser()
p.add_argument("--candidate", required=True)
p.add_argument("--gnu", required=True)
args = p.parse_args()
candidate, compiler = (Path(x).resolve() for x in (args.candidate, args.gnu))
fixture = Path(__file__).with_name("date_range.f90").read_text()

with tempfile.TemporaryDirectory() as tmp:
    source = Path(tmp) / "dates.f90"
    exe = Path(tmp) / "reference"

    def run(*cmd):
        return subprocess.run(cmd, cwd=tmp, capture_output=True, text=True, timeout=45)

    for variant, expected in (
        (fixture, "03/14/2024:12/31/2025"),
        (fixture.replace("d1,trim(delim_),d2", "d1,trim(delim_),d1"), "03/14/2024:03/14/2024"),
    ):
        source.write_text(variant)
        compile_ref = run(compiler, "-std=f2018", "-fcheck=all", source, "-o", exe)
        assert compile_ref.returncode == 0, compile_ref
        ref, act = run(exe), run(candidate, source)
        assert ref.returncode == act.returncode == 0, (ref, act)
        assert ref.stdout == act.stdout and act.stdout.splitlines()[0] == expected, (ref, act)

    for variant, diagnostic in (
        (fixture.replace("len=21", "len=20"), "exceeds character length"),
        (fixture.replace('character(len=21) :: str', 'character(len=21) :: str, scratch').replace(
            'write (str,"(2(i2.2', 'write (scratch,"(2(i2.2'), "derived internal write"),
    ):
        source.write_text(variant)
        act = run(candidate, source)
        assert act.returncode != 0 and not act.stdout and diagnostic in act.stderr.lower(), act
