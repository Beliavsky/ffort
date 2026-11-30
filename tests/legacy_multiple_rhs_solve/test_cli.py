"""Compare nested multiple-right-hand-side matrix solve with GNU Fortran."""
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
        ("call solve_core(n,scratch,nb,c,flag)", "call solve_core(n,(scratch),nb,c,flag)"),
        ("call solve_core(n,scratch,nb,c,flag)", "call solve_core(n,scratch,nb,(c),flag)"),
        ("call solve_core(n,scratch,nb,c,flag)", "call solve_core(n,scratch,nb,c,(flag))"),
        ("call solve_core(n,scratch,nb,c,flag)", "call solve_core(n,scratch,nb,c,flag+1)"),
        ("call solve_core(n,scratch,nb,c,flag)", "call solve_core(n,a,nb,c,flag)"),
        ("call solve_core(n,scratch,nb,c,flag)", "call solve_core(n,scratch,nb,c,n)"),
        ("call solve_copy(2,3,a,b,answer)", "call solve_copy(2,3,a,b,b)"),
        ("call solve_copy(2,3,a,b,answer)", "call solve_copy(2,3,a,b,(answer))"),
    ]:
        assert old in code
        source.write_text(code.replace(old,new))
        r = run([ffort, "--check", source], work)
        assert r.returncode == 1 and r.stderr and "Backtrace" not in r.stderr, (old, new, r.stdout, r.stderr)
    source.write_text(code.replace("[0d0,2d0,1d0,3d0]", "[0d0,0d0,1d0,3d0]"))
    r = run([ffort, source], work)
    assert r.returncode == 1 and "Singular matrix at step" in r.stdout and "Backtrace" not in r.stderr, (r.stdout,r.stderr)
print("PASS multiple RHS, live local scratch, writable status, and expression/alias rejection")
