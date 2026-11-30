"""Bounded explicit INOUT array function: root assignment and private copyout."""
import argparse
from pathlib import Path
import subprocess
import tempfile

p = argparse.ArgumentParser(description=__doc__)
p.add_argument("--candidate", required=True, type=Path)
p.add_argument("--gnu", required=True, type=Path)
a = p.parse_args()
ff, gnu = a.candidate.resolve(), a.gnu.resolve()
source = Path(__file__).with_name("case.f90").read_text()
with tempfile.TemporaryDirectory() as tmp:
    src, exe = Path(tmp)/"case.f90", Path(tmp)/"reference"

    def run(*argv):
        return subprocess.run(argv, cwd=tmp, capture_output=True, text=True, timeout=40)

    src.write_text(source)
    built = run(gnu, "-std=f2018", "-fcheck=all", src, "-o", exe)
    assert built.returncode == 0, built
    g, f = run(exe), run(ff, src)
    assert g.returncode == f.returncode == 0 and g.stdout == f.stdout, (g, f)
    assert f.stdout.split() == ["12", "13"], f
    for line in ("x=update(x,2.0)", "y(2:4)=1.0+update(x,2.0)", "y(2:4)=update(x(::2),2.0)",
                 "print *, update(x,2.0)", "where (y(2:4)>=0.0) y(2:4)=update(x,2.0)"):
        src.write_text(source.replace("y(2:4)=update(x,2.0)", line))
        f = run(ff, "--check", src)
        assert f.returncode in (1, 2) and "Backtrace" not in f.stderr, f
    src.write_text(source.replace("real, intent(inout) :: x(:)", "real, intent(in) :: x(:)", 1))
    f = run(ff, "--check", src)
    assert f.returncode == 1 and "INTERFACE INTENT differs" in f.stderr, f
print("PASS private vector function copyback and direct assignment guards")
