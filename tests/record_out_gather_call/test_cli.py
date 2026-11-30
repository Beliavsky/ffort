"""Check readonly vector gathering before a same-owner allocatable OUT call."""
import argparse
from pathlib import Path
import subprocess
import tempfile

p = argparse.ArgumentParser()
p.add_argument("--candidate", required=True)
p.add_argument("--gnu", required=True)
args = p.parse_args()
candidate, compiler = (Path(x).resolve() for x in (args.candidate, args.gnu))
fixture = Path(__file__).with_name("record_out_gather.f90").read_text()

with tempfile.TemporaryDirectory() as tmp:
    source = Path(tmp) / "gather.f90"
    exe = Path(tmp) / "reference"

    def run(*cmd):
        return subprocess.run(cmd, cwd=tmp, text=True, capture_output=True, timeout=45)

    for variant, expected in (
        (fixture, ["2017", "1999", "2017"]),
        (fixture.replace("ipos(3)", "ipos(0)").replace("    ipos=[1,-1,1]\n", "")
                .replace("print '(3i8)',output(1)%y,output(2)%y,output(3)%y", "print *,size(output)"), ["0"]),
    ):
        source.write_text(variant)
        ref = run(compiler, "-std=f2018", "-fcheck=all", source, "-o", exe)
        assert ref.returncode == 0, ref
        ref, act = run(exe), run(candidate, source)
        assert ref.returncode == act.returncode == 0, (ref, act)
        assert ref.stdout.split() == act.stdout.split() == expected, (ref, act)

    source.write_text(fixture.replace("ipos=[1,-1,1]", "ipos=[1,-2,1]"))
    act = run(candidate, source)
    assert act.returncode != 0 and not act.stdout and "bound" in act.stderr.lower(), act
