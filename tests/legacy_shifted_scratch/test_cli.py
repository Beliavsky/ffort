"""An early automatic REAL(8) workspace bound and its legacy extent anchor."""
import argparse
from pathlib import Path
import subprocess
import tempfile

parser = argparse.ArgumentParser()
parser.add_argument("--candidate", required=True, type=lambda x: Path(x).resolve())
parser.add_argument("--gnu", required=True, type=lambda x: Path(x).resolve())
args = parser.parse_args()
case = Path(__file__).resolve().with_name("case.f90")

with tempfile.TemporaryDirectory() as root:
    wd = Path(root)
    exe = wd / "ref"

    def run(*argv):
        return subprocess.run(argv, cwd=wd, text=True, capture_output=True, timeout=30)

    build = run(args.gnu, "-std=f2018", "-pedantic-errors", "-fcheck=all", case, "-o", exe)
    assert build.returncode == 0, build
    gnu, ffort = run(exe), run(args.candidate, case)
    assert gnu.returncode == ffort.returncode == 0, (gnu, ffort)
    assert gnu.stdout.split() == ffort.stdout.split() == "15 0 2 4 9".split(), (gnu, ffort)
    print("PASS: local n+1 workspace with populated and empty inputs")
    text = case.read_text()
    for label, old, new in [
        ("unanchored extent", "real(8) :: x(n)", "real(8) :: x(3)"),
        ("extent mutation", "    work(1)=0d0", "    n=1\n    work(1)=0d0"),
    ]:
        changed = wd / "negative.f90"
        changed.write_text(text.replace(old, new))
        result = run(args.candidate, changed)
        assert result.returncode != 0 and not result.stdout, (label, result)
        print("PASS:", label)
