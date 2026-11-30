"""Compare scalar overloaded comparisons of nested readonly array elements."""
import argparse
from pathlib import Path
import subprocess
import tempfile

p = argparse.ArgumentParser()
p.add_argument("--candidate", required=True)
p.add_argument("--gnu", required=True)
args = p.parse_args()
candidate, compiler = (Path(x).resolve() for x in (args.candidate, args.gnu))
fixture = Path(__file__).with_name("nested_relation.f90").read_text()

with tempfile.TemporaryDirectory() as tmp:
    source = Path(tmp) / "compare.f90"
    exe = Path(tmp) / "reference"

    def run(*cmd):
        return subprocess.run(cmd, cwd=tmp, text=True, capture_output=True, timeout=45)

    for variant in (
        fixture,
        fixture.replace("pure integer function find", "integer function find"),
        fixture.replace("if(wanted < dates(1))return", "if(dates(2) < dates(1))return\n    if(wanted < dates(1))return"),
    ):
        source.write_text(variant)
        compile_ref = run(compiler, "-std=f2018", "-fcheck=all", source, "-o", exe)
        assert compile_ref.returncode == 0, compile_ref
        ref, act = run(exe), run(candidate, source)
        assert ref.returncode == act.returncode == 0, (ref, act)
        assert ref.stdout == act.stdout == "2\n0\nT\nF\n", (ref, act)

    for variant, message in (
        (fixture.replace("wanted < dates(1)", "wanted < dates(0)"), "bounds"),
        (fixture.replace("intent(in):: dates(:),wanted", "intent(in), target:: dates(:),wanted"), ""),
    ):
        source.write_text(variant)
        act = run(candidate, source)
        assert act.returncode != 0 and not act.stdout and message in act.stderr.lower(), act
