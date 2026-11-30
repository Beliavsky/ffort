"""Compare a scalar seed and matrix-to-vector sequence transfer with GNU Fortran."""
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
    assert len(expected) == 15
    r = run([ffort, "--check", source], work)
    assert r.returncode == 0, (r.stdout, r.stderr)
    r = run([ffort, source], work)
    assert r.returncode == 0, (r.stdout, r.stderr)
    actual = list(map(float, r.stdout.split()))
    assert len(actual) == 15 and max(abs(x-y) for x,y in zip(actual, expected)) < 1e-8, actual
    for old, new in [
        ("z = next_value(seed)", "z = 1d0 + next_value(seed)"),
        ("call fill_vector(5,seed,x)", "call fill_vector(seed,seed,x)"),
        ("z = next_value(seed)", "z = next_value((seed))"),
        ("call fill_vector(5,seed,x)", "call fill_vector(5,seed,(x))"),
        ("call fill_vector(m*n,seed,a)", "call fill_vector(m*n,(seed),a)"),
        ("call fill_vector(m*n,seed,a)", "call fill_vector(m*n,seed,(a))"),
        ("call fill_vector(m*n,seed,a)", "call fill_vector(m*m,seed,a)"),
        ("        seed=seed+i", "        n=n+1\n        seed=seed+i"),
    ]:
        assert old in code
        source.write_text(code.replace(old,new))
        r = run([ffort, "--check", source], work)
        assert r.returncode == 1 and r.stderr and "Backtrace" not in r.stderr, (old, new, r.stdout, r.stderr)
    source.write_text(code.replace("call fill_vector(5,seed,x)", "call fill_vector(7,seed,x)"))
    r = run([ffort, source], work)
    assert r.returncode == 2 and "fewer elements" in r.stderr and "Backtrace" not in r.stderr, (r.stdout,r.stderr)
print("PASS scalar state, column-major prefix, nested copyback, empty span and invalid associations")
