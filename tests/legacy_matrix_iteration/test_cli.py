"""Compare a matrix power and power-method iteration with GNU Fortran."""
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
    assert len(expected) == 7
    r = run([ffort, "--check", source], work)
    assert r.returncode == 0, (r.stdout, r.stderr)
    r = run([ffort, source], work)
    assert r.returncode == 0, (r.stdout, r.stderr)
    actual = list(map(float, r.stdout.split()))
    assert len(actual) == 7 and max(abs(x-y) for x,y in zip(actual, expected)) < 1e-8, actual
    for old, new in [
        ("call set_eye(n,b)", "call set_eye(n,(b))"),
        ("call set_eye(n,b)", "call set_eye(n,a)"),
        ("call matrix_power(2,a,3,b)", "call matrix_power(2,a,3,a)"),
        ("call matrix_power(2,a,3,b)", "call matrix_power(2,a,3,(b))"),
        ("call estimate(2,a,r,v)", "call estimate(2,a,(r),v)"),
        ("    do i=1,k", "    k=k+1\n    do i=1,k"),
    ]:
        assert old in code
        source.write_text(code.replace(old,new))
        r = run([ffort, "--check", source], work)
        assert r.returncode == 1 and r.stderr and "Backtrace" not in r.stderr, (old, new, r.stdout, r.stderr)
    source.write_text(code.replace("call matrix_power(2,a,0,b)", "call matrix_power(2,a,-1,b)"))
    r = run([ffort, source], work)
    assert r.returncode == 1 and r.stdout == "Negative power       -1\n" and "Backtrace" not in r.stderr
print("PASS matrix power, eigenvector estimate, and unsafe associations rejected")
