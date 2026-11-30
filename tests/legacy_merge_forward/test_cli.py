"""Two readonly vector inputs, a checked sum extent, and a scalar output."""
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
    assert gnu.stdout.split() == ffort.stdout.split() == "7 1 1 2 2 4 5 6 -99 0 1 1 2 2 4 5 6 -99".split(), (gnu, ffort)
    print("PASS: forwarded readonly array, private status and untouched output tail")
    text = case.read_text()
    invalid = wd / "unsorted.f90"
    invalid.write_text(text.replace("1d0,2d0,2d0,5d0", "2d0,1d0,2d0,5d0"))
    build = run(args.gnu, "-std=f2018", "-pedantic-errors", "-fcheck=all", invalid, "-o", exe)
    assert build.returncode == 0, build
    gnu, ff = run(exe), run(args.candidate, invalid)
    assert gnu.returncode == ff.returncode == 5 and not ff.stdout, (gnu, ff)
    print("PASS: nested status propagates and prevents an unsorted merge")
    for label, old, new in [
        ("child modifies input", "    status=0", "    if(n>0)a(1)=0d0\n    status=0"),
        ("child prefers unchecked prefix", "    ncopy=na", "    ncopy=na+1"),
        ("same local used for extent and status", "ncopy,a,status", "ncopy,a,ncopy"),
        ("output vector forwarded", "ncopy,a,status", "ncopy,c,status"),
    ]:
        changed = wd / "negative.f90"
        changed.write_text(text.replace(old, new))
        result = run(args.candidate, changed)
        assert result.returncode != 0 and not result.stdout, (label, result)
        print("PASS:", label)
