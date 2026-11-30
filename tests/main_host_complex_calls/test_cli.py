"""Explicit MAIN interfaces reached from a contained subroutine."""
import argparse
from pathlib import Path
import subprocess
import tempfile

p = argparse.ArgumentParser(description=__doc__)
p.add_argument("--candidate", required=True, type=Path)
p.add_argument("--gnu", required=True, type=Path)
a = p.parse_args()
ff, gnu = a.candidate.resolve(), a.gnu.resolve()
case = Path(__file__).with_name("case.f90").read_text()
with tempfile.TemporaryDirectory() as tmp:
    wd = Path(tmp)
    f, exe = wd/"case.f90", wd/"reference.exe"
    def run(*argv):
        return subprocess.run(argv, cwd=wd, capture_output=True, text=True, timeout=35)
    f.write_text(case)
    build = run(gnu, "-std=f2018", "-fcheck=all", f, "-o", exe)
    assert build.returncode == 0, build
    x,y = run(ff,f),run(exe)
    assert x.returncode == y.returncode == 0 and x.stdout == y.stdout, (x,y)
    assert x.stdout.split() == ["6.0"], x
    for bad in (
        case.replace("call work(a(1:n))", "call work(a(1:n:2))"),
        case.replace("complex(8) :: a(size(r))", "complex(8), target :: a(size(r))"),
        case.replace("intent(in) :: r(:)", "intent(inout) :: r(:)"),
    ):
        f.write_text(bad)
        r = run(ff,"--check",f)
        assert r.returncode in (1, 2) and "Backtrace" not in r.stderr, r
print("PASS exact MAIN host interfaces with private complex sections and read-only formal forwarding")
