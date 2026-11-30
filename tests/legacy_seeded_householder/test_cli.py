"""Compare a seeded nested Householder workspace with GNU Fortran."""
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
    assert len(expected) == 10
    r = run([ffort, "--check", source], work)
    assert r.returncode == 0, (r.stdout, r.stderr)
    r = run([ffort, source], work)
    assert r.returncode == 0, (r.stdout, r.stderr)
    actual = list(map(float, r.stdout.split()))
    assert len(actual) == 10 and max(abs(x-y) for x,y in zip(actual, expected)) < 1e-8, actual
    for old, new in [
        ("call make_vector(n,col,j,v)", "call make_vector(n,col,j,(v))"),
        ("call make_vector(n,col,j,v)", "call make_vector(n,col,j,col)"),
        ("call postmultiply(n,(q),v,q)", "call postmultiply(n,q,v,q)"),
        ("call postmultiply(n,(q),v,q)", "call postmultiply(n,(q),v,(q))"),
        ("x=next_uniform(seed)", "x=next_uniform((seed))"),
        ("x=next_uniform(seed)", "x=next_uniform(seed)+1d0"),
        ("col(i)=normal_value(seed)", "col(i+1)=normal_value(seed)"),
        ("col(i)=normal_value(seed)", "col(i)=normal_value((seed))"),
        ("    q(1:n,1:n)=t(1:n,1:n)", "    a(1,1)=0d0\n    q(1:n,1:n)=t(1:n,1:n)"),
    ]:
        assert old in code
        source.write_text(code.replace(old,new))
        r = run([ffort, "--check", source], work)
        assert r.returncode == 1 and r.stderr and "Backtrace" not in r.stderr, (old, new, r.stdout, r.stderr)
print("PASS seeded local workspace, snapshot, and unsafe associations rejected")
