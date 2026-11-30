"""Check formatted read-only record gathers against bounds-checked GNU."""
import argparse
from pathlib import Path
import subprocess
import tempfile

p = argparse.ArgumentParser()
p.add_argument("--candidate", required=True)
p.add_argument("--gnu", required=True)
args = p.parse_args()
candidate, compiler = (Path(x).resolve() for x in (args.candidate, args.gnu))
fixture = Path(__file__).with_name("write_gather.f90").read_text()

with tempfile.TemporaryDirectory() as tmp:
    source = Path(tmp) / "gather.f90"
    exe = Path(tmp) / "reference"

    def run(*cmd):
        return subprocess.run(cmd, cwd=tmp, capture_output=True, text=True, timeout=45)

    ratio = fixture.replace("integer :: ndays,outu_", "integer :: ndays,outu_\nreal :: years")
    ratio = ratio.replace("if (ndays < 1) return", "if (ndays < 1) return\nyears=2.0")
    ratio = ratio.replace(",',#obs,',i0)", ",',#obs,',i0,',',f4.1)")
    ratio = ratio.replace("dates([1,ndays]),ndays", "dates([ndays,1]),ndays,ndays/years")
    for variant, expected in (
        (fixture, "date range,02/16/2001,04/29/2003,#obs,3\ndate range,11/04/1999,11/04/1999,#obs,1\n"),
        (ratio, "date range,04/29/2003,02/16/2001,#obs,3, 1.5\ndate range,11/04/1999,11/04/1999,#obs,1, 0.5\n"),
    ):
        source.write_text(variant)
        compile_ref = run(compiler, "-std=f2018", "-fcheck=all", source, "-o", exe)
        assert compile_ref.returncode == 0, compile_ref
        ref, act = run(exe), run(candidate, source)
        assert ref.returncode == act.returncode == 0, (ref, act)
        assert ref.stdout == act.stdout == expected, (ref, act)

    for variant, diagnostic in (
        (fixture.replace("dates([1,ndays])", "dates([0,ndays])"), "out of bounds"),
        (fixture.replace("outu_ = 6", "outu_ = 9"), "standard output"),
        (fixture.replace("intent(in) :: dates", "intent(in), optional :: dates"), ""),
    ):
        source.write_text(variant)
        act = run(candidate, source)
        assert act.returncode != 0 and not act.stdout and diagnostic in act.stderr.lower(), act
