"""Compare a spectral norm through mutable local workspace with GNU Fortran."""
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
    assert len(expected) == 1
    r = run([ffort, "--check", source], work)
    assert r.returncode == 0, (r.stdout, r.stderr)
    r = run([ffort, source], work)
    assert r.returncode == 0, (r.stdout, r.stderr)
    actual = list(map(float, r.stdout.split()))
    assert len(actual) == 1 and max(abs(x-y) for x,y in zip(actual, expected)) < 1e-8, actual
    for old, new in [
        ("call rotate2(m,w)", "call rotate2(m,(w))"),
        ("call rotate2(m,w)", "call rotate2(m,w+0d0)"),
        ("call rotate2(m,w)", "call rotate2(m,a)"),
        ("call rotate2(m,w)", "call rotate2(n,w)"),
        ("call diagonal(m,w,d)", "call diagonal(m,w,(d))"),
        ("norm_f(n,n,w)", "norm_f(n,n-1,w)"),
        ("    norm_f=sqrt", "    a(1,1)=4d0\n    norm_f=sqrt"),
        ("        w(1,1) = t+u", "        n = 1\n        w(1,1) = t+u"),
        ]:
        assert old in code
        source.write_text(code.replace(old,new))
        r = run([ffort, "--check", source], work)
        assert r.returncode == 1 and r.stderr and "Backtrace" not in r.stderr, (old, new, r.stdout, r.stderr)
print("PASS spectral norm, nested live workspace, and unsafe associations rejected")
