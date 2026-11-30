"""Nested INOUT operates on a private snapshot of an explicit complex OUT."""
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
    assert x.stdout.split() == ["11.0","-3.0"], x
    f.write_text(case.replace("    x=cmplx(10.0_8,1.0_8,kind=8)\n",""))
    r = run(ff,f)
    assert r.returncode == 2 and ("undefined" in r.stderr.lower() or "uninitialized" in r.stderr.lower()), r
    for bad in (
        case.replace("    call work(x)","    call work(x(:))"),
        case.replace("intent(out) :: x","intent(in) :: x").replace("    x=cmplx(10.0_8,1.0_8,kind=8)\n",""),
    ):
        f.write_text(bad)
        r = run(ff,"--check",f)
        assert r.returncode == 1 and "Backtrace" not in r.stderr, r
print("PASS initialized complex OUT to nested INOUT snapshot, undefined and non-writable guards")
