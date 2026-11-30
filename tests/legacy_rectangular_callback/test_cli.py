"""Compare a rectangular finite-difference callback with GNU Fortran."""
import argparse
from pathlib import Path
import subprocess
import tempfile

parser = argparse.ArgumentParser()
parser.add_argument("--candidate", type=Path, required=True)
parser.add_argument("--gnu", type=Path, required=True)
args = parser.parse_args()
ffort, gnu = args.candidate.resolve(), args.gnu.resolve()
code = Path(__file__).with_name("case.f90").read_text()


def run(argv, work):
    return subprocess.run(argv, cwd=work, text=True, capture_output=True, timeout=60)


with tempfile.TemporaryDirectory() as work:
    source = Path(work, "case.f90")
    native = Path(work, "gnu")
    source.write_text(code)
    r = run([gnu, "-std=f2018", "-fcheck=all", source, "-o", native], work)
    assert r.returncode == 0, (r.stdout, r.stderr)
    r = run([native], work)
    assert r.returncode == 0, (r.stdout, r.stderr)
    expected = list(map(float, r.stdout.split()))
    assert len(expected) == 6
    r = run([ffort, "--check", source], work)
    assert r.returncode == 0, (r.stdout, r.stderr)
    r = run([ffort, source], work)
    assert r.returncode == 0, (r.stdout, r.stderr)
    actual = list(map(float, r.stdout.split()))
    assert len(actual) == 6 and max(abs(x-y) for x,y in zip(actual, expected)) < 1e-8, actual
    for old, new in [
        ("call fun(m,n,x,base)", "call fun(m,n,x,(base))"),
        ("call fun(m,n,x,base)", "call fun(m,n,x,base+0d0)"),
        ("call fun(m,n,x,base)", "call fun(m,n,x,x)"),
        ("call fun(m,n,x,base)", "call fun(n,m,x,base)"),
        ("call fun(m,n,x,base)", "call fun(m,n,x)"),
        ("real(8) :: x(n),y(m)", "real(8) :: x(n),y(n)"),
        ("        y(i) =", "        x(1) = 99d0\n        y(i) ="),
        ("        y(i) =", "        n = 1\n        y(i) ="),
        ("model,x,jmat)", "model,(x),jmat)"),
        ("model,x,jmat)", "model,x,(jmat))"),
    ]:
        assert old in code
        source.write_text(code.replace(old,new))
        r = run([ffort, "--check", source], work)
        assert r.returncode == 1 and r.stderr and "Backtrace" not in r.stderr, (old, new, r.stdout, r.stderr)
print("PASS rectangular Jacobian, writable output and expression/alias rejection")
