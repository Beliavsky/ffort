"""Read-only standalone matrix reporting and nested exact-shape forwarding."""
import argparse
from pathlib import Path
import subprocess
import tempfile

parser = argparse.ArgumentParser()
parser.add_argument("--candidate", required=True, type=lambda p: Path(p).resolve())
parser.add_argument("--gnu", required=True, type=lambda p: Path(p).resolve())
args = parser.parse_args()
source = Path(__file__).with_name("report.f90").resolve()

with tempfile.TemporaryDirectory() as tmp:
    wd = Path(tmp)
    native = wd / "native"

    def run(*argv):
        return subprocess.run(argv, cwd=wd, text=True, capture_output=True, timeout=40)

    build = run(args.gnu, "-std=f2008", "-pedantic-errors", "-fcheck=all", source, "-o", native)
    assert build.returncode == 0, build
    gnu, ffort = run(native), run(args.candidate, source)
    assert gnu.returncode == ffort.returncode == 0, (gnu, ffort)
    assert gnu.stdout.splitlines()[:-1] == ffort.stdout.splitlines()[:-1], (gnu, ffort)
    assert gnu.stdout.split() == ffort.stdout.split() == [
        "even", "integers", "2", "8", "4", "10", "6", "12", "empty", "matrix", "12",
    ], (gnu, ffort)
    print("PASS: titles, formatted matrix rows, empty prefix and unchanged actual")

    bad = wd / "bad.f90"
    for old, new in [
        ("call report_rows(m,n,a,", "call report_rows(n,m,a,"),
        ("write(*,'(a)') trim(title)", "a(1,1)=42\n    write(*,'(a)') trim(title)"),
        ("write(*,'(a)') trim(title)", "write(title,'(a)') 'changed'"),
    ]:
        bad.write_text(source.read_text().replace(old, new))
        ffort = run(args.candidate, "--check", bad)
        assert ffort.returncode != 0, (new, ffort)
    print("PASS: mismatched shape, matrix write and title write are rejected")

    bad.write_text(source.read_text().replace("report_all(3,2,a", "report_all(4,2,a"))
    ffort = run(args.candidate, bad)
    assert ffort.returncode != 0 and "fewer elements" in ffort.stderr and not ffort.stdout, ffort
    print("PASS: backing capacity is checked before output")
