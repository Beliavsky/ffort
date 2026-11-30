"""Compare a row reduction with a local rectangular work matrix with GNU Fortran."""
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
    assert len(expected) == 11
    r = run([ffort, "--check", source], work)
    assert r.returncode == 0, (r.stdout, r.stderr)
    r = run([ffort, source], work)
    assert r.returncode == 0, (r.stdout, r.stderr)
    actual = list(map(float, r.stdout.split()))
    assert len(actual) == 11 and max(abs(x-y) for x,y in zip(actual, expected)) < 1e-8, actual
    for old, new in [
        ("call reduce(m,n,w,det)", "call reduce(m,n,(w),det)"),
        ("call basis(2,3,a,1,bas)", "call basis(2,3,a,1,(bas))"),
        ("call reduce(m,n,w,det)", "call reduce(m,n,a,det)"),
        ("call reduce(m,n,w,det)", "call reduce(m,n,w,(det))"),
        ("call reduce(m,n,w,det)", "call reduce(n,m,w,det)"),
        ("        pivot=w(i,i)", "        n=n+1\n        pivot=w(i,i)"),
        ("    machine_eps = epsilon(1d0)", "    print *, 9\n    machine_eps = epsilon(1d0)"),
    ]:
        assert old in code
        source.write_text(code.replace(old,new))
        r = run([ffort, "--check", source], work)
        assert r.returncode == 1 and r.stderr and "Backtrace" not in r.stderr, (old, new, r.stdout, r.stderr)
print("PASS RREF, nullspace, scalar result and invalid associations")
