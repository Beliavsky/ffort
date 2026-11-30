"""Initializers at continued declarators with inherited and entity shapes."""
import argparse
from pathlib import Path
import subprocess
import tempfile

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("--candidate", required=True, type=Path)
parser.add_argument("--gnu", required=True, type=Path)
args = parser.parse_args()
ff, gnu = args.candidate.resolve(), args.gnu.resolve()
case = Path(__file__).with_name("case.f90").read_text()
with tempfile.TemporaryDirectory() as tmp:
    wd = Path(tmp)
    f, exe = wd / "case.f90", wd / "reference"

    def run(*argv):
        return subprocess.run(argv, cwd=wd, capture_output=True, text=True, timeout=30)

    for src in (case, case.replace("\n", "\r\n")):
        f.write_bytes(src.encode("ascii"))
        built = run(gnu, "-std=f2018", "-fcheck=all", f, "-o", exe)
        assert built.returncode == 0, built
        a,b = run(ff, f), run(exe)
        assert a.returncode == b.returncode == 0 and a.stdout == b.stdout, (a,b)
        assert a.stdout.split() == ["21.0","28.0","35.0"], a
    f.write_text(case.replace("5.0_8,7.0_8,11.0_8", "5.0_8,7.0_8"))
    bad = run(ff, "--check", f)
    assert bad.returncode == 1 and "shape" in bad.stderr.lower() and "Backtrace" not in bad.stderr, bad
print("PASS inherited and explicit continued initializer shape, CRLF and LF, and extent rejection")
