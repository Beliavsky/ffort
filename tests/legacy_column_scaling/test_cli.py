"""Compare a column scaling on rectangular matrices with GNU Fortran."""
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
    assert len(expected) == 12
    r = run([ffort, "--check", source], work)
    assert r.returncode == 0, (r.stdout, r.stderr)
    r = run([ffort, source], work)
    assert r.returncode == 0, (r.stdout, r.stderr)
    actual = list(map(float, r.stdout.split()))
    assert len(actual) == 12 and max(abs(x-y) for x,y in zip(actual, expected)) < 1e-8, actual
    for old, new in [
        ("call min_columns(m,n,x,lo)", "call min_columns(m,n,x,(lo))"),
        ("call min_columns(m,n,x,lo)", "call min_columns(n,m,x,lo)"),
        ("call normalize(3,2,x,a)", "call normalize(3,2,x,x)"),
        ("call normalize(3,2,x,a)", "call normalize(3,2,x,(a))"),
        ("        z(j)=minval", "        x(1,j)=8d0\n        z(j)=minval"),
        ("    call max_columns(m,n,x,hi)", "    a=a+1d0\n    call max_columns(m,n,x,hi)"),
    ]:
        assert old in code
        source.write_text(code.replace(old,new) if "a=a+1d0" not in new else new.join(code.rsplit(old,1)))
        r = run([ffort, "--check", source], work)
        assert r.returncode == 1 and r.stderr and "Backtrace" not in r.stderr, (old, new, r.stdout, r.stderr)
print("PASS column extrema, readonly input, and invalid associations")
