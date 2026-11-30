"""Compare a scoped CHAR(1) reporting and substring stores with GNU Fortran."""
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
    assert expected.splitlines() == ["Signs","          123","       1  -0+","       2  +-0"]
    r = run([ffort, "--check", source], work)
    assert r.returncode == 0, (r.stdout, r.stderr)
    r = run([ffort, source], work)
    assert r.returncode == 0, (r.stdout, r.stderr)
    assert r.stdout == expected, (r.stdout, expected)
    for old, new in [
        ("    character :: symbol_for\n    write", "    character(2) :: symbol_for\n    write"),
        ("symbol_for(a(i,j))", "symbol_for(a(i,:))"),
        ("    if (x<0d0) then", "    x=1d0\n    if (x<0d0) then"),
        ("    write (*,'(a)') trim(title)", "    a(1,1)=0d0\n    write (*,'(a)') trim(title)"),
    ]:
        assert old in code
        source.write_text(code.replace(old,new))
        r = run([ffort, "--check", source], work)
        assert r.returncode == 1 and r.stderr and "Backtrace" not in r.stderr, (old, new, r.stdout, r.stderr)
    source.write_text(code.replace("row(j+1-jlo:j+1-jlo)=symbol_for", "if (j<jhi) row(j+1-jlo:j+1-jlo)=symbol_for"))
    r = run([ffort, source], work)
    assert r.returncode == 2 and "uninitialized substring base" in r.stderr and "Backtrace" not in r.stderr, (r.stdout,r.stderr)
print("PASS CHARACTER result to row substring and unchanged input")
