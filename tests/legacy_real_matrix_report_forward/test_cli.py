"""Compare a nested REAL matrix report with GNU Fortran."""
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
    expected = r.stdout
    assert len(expected.splitlines()) == 6
    r = run([ffort, "--check", source], work)
    assert r.returncode == 0, (r.stdout, r.stderr)
    r = run([ffort, source], work)
    assert r.returncode == 0, (r.stdout, r.stderr)
    assert r.stdout == expected, (r.stdout, expected)
    for old, new in [
        ("call report_part(m,n,a,1,1,m,n,title)", "call report_part(n,m,a,1,1,m,n,title)"),
        ("    write (*,'(a)') trim(title)", "    a(1,1)=0d0\n    write (*,'(a)') trim(title)"),
        ("    width=jhi-jlo+1", "    jhi=jhi-1\n    width=jhi-jlo+1"),
        ("write(entries(j-jlo+1),'(g14.6)') a(i,j)", "write(title,'(g14.6)') a(i,j)"),
    ]:
        assert old in code
        source.write_text(code.replace(old,new))
        r = run([ffort, "--check", source], work)
        assert r.returncode == 1 and r.stderr and "Backtrace" not in r.stderr, (old, new, r.stdout, r.stderr)
print("PASS read-only matrix reports, subrange, empty case, and mutation rejection")
