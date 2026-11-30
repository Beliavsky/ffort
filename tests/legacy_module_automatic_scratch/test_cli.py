"""Legacy module work arrays size from checked entry values and MAX."""
import argparse
from pathlib import Path
import subprocess
import tempfile

parser = argparse.ArgumentParser()
parser.add_argument("--candidate", required=True, type=lambda x: Path(x).resolve())
parser.add_argument("--gnu", required=True, type=lambda x: Path(x).resolve())
args = parser.parse_args()
source = Path(__file__).with_name("scratch.f90").resolve()

with tempfile.TemporaryDirectory() as tmp:
    wd = Path(tmp)
    native = wd / "native"

    def run(*argv):
        return subprocess.run(argv, cwd=wd, text=True, capture_output=True, timeout=40)

    build = run(args.gnu, "-std=f2008", "-pedantic-errors", "-fcheck=all", source, "-o", native)
    assert build.returncode == 0, build
    gnu, ffort = run(native), run(args.candidate, source)
    assert gnu.returncode == ffort.returncode == 0, (gnu, ffort)
    assert gnu.stdout.split() == ffort.stdout.split() == ["47", "25"], (gnu, ffort)
    print("PASS: local matrix, MAX-sized vector and rank-three scratch resized per call")

    change = wd / "invalid.f90"
    for text, expected in [
        (source.read_text().replace("buf(max(m+1,n))", "buf(max(m+2147483647,n))", 1), "overflow"),
        (source.read_text().replace("        answer=0", "        m=1\n        answer=0"), "without intent"),
        (source.read_text().replace("        integer :: i,j\n", "").replace(
            "        real(8) :: copy", "        integer :: i,j\n        real(8) :: copy").replace(
            "buf(max(m+1,n))", "buf(max(j+1,n))", 1), "automatic array bound"),
    ]:
        change.write_text(text)
        ff = run(args.candidate, change)
        assert ff.returncode != 0 and not ff.stdout and expected in ff.stderr.lower(), ff
        print("PASS: rejected", expected)
