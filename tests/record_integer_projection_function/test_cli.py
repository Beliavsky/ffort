"""Compare projected record-field arithmetic used by a vector-returning function."""
import argparse
from pathlib import Path
import subprocess
import tempfile

p = argparse.ArgumentParser()
p.add_argument("--candidate", required=True)
p.add_argument("--gnu", required=True)
args = p.parse_args()
candidate, compiler = (Path(x).resolve() for x in (args.candidate, args.gnu))
fixture = Path(__file__).with_name("projection.f90").read_text()

with tempfile.TemporaryDirectory() as tmp:
    source = Path(tmp) / "projection.f90"
    exe = Path(tmp) / "reference"

    def run(*cmd):
        return subprocess.run(cmd, cwd=tmp, capture_output=True, text=True, timeout=45)

    for variant in (fixture, fixture.replace("dates%month + months_in_year*dates%year", "dates%month")):
        source.write_text(variant)
        compile_ref = run(compiler, "-std=f2018", "-fcheck=all", source, "-o", exe)
        assert compile_ref.returncode == 0, compile_ref
        ref, act = run(exe), run(candidate, source)
        assert ref.returncode == act.returncode == 0, (ref, act)
        assert ref.stdout == act.stdout == "     2     4\n     0\n", (ref, act)

    for variant in (
        fixture.replace("intent(in) :: ivec", "intent(inout) :: ivec"),
        fixture.replace("integer, parameter :: months_in_year=12", "integer :: months_in_year=12"),
        fixture.replace("intent(in) :: dates", "intent(in), optional :: dates"),
        fixture.replace("month=1, year=2000", "month, year=2000"),
    ):
        source.write_text(variant)
        act = run(candidate, source)
        assert act.returncode != 0 and not act.stdout, act
