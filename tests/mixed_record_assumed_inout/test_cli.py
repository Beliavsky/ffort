"""Assumed-shape INOUT for a private allocated mixed record vector."""
import argparse
from pathlib import Path
import subprocess
import tempfile

parser = argparse.ArgumentParser()
parser.add_argument("--candidate", required=True, type=lambda p: Path(p).resolve())
parser.add_argument("--gnu", required=True, type=lambda p: Path(p).resolve())
args = parser.parse_args()
cases = Path(__file__).resolve().parent

with tempfile.TemporaryDirectory() as tmp:
    wd = Path(tmp)
    native = wd / "native"

    def run(*argv):
        return subprocess.run(argv, cwd=wd, text=True, capture_output=True, timeout=40)

    for name in ("witness", "query", "legacy-allocatable"):
        source = cases / (name + ".f90")
        build = run(args.gnu, "-std=f2008", "-pedantic-errors", "-fcheck=all", source, "-o", native)
        assert build.returncode == 0, build
        gnu, ffort = run(native), run(args.candidate, source)
        assert gnu.returncode == ffort.returncode == 0, (gnu, ffort)
        assert gnu.stdout.split() == ffort.stdout.split() == ["-4", "8", "7", "3", "9"], (gnu, ffort)
    print("PASS: formal base 1, caller base -4, SIZE, mixed child arrays and unrelated fields preserved")

    ff = run(args.candidate, "--check", cases / "alias.f90")
    assert ff.returncode != 0 and not ff.stdout and "conflict" in ff.stderr.lower(), ff
    ff = run(args.candidate, cases / "unallocated.f90")
    assert ff.returncode == 2 and not ff.stdout and "allocat" in ff.stderr.lower(), ff
    print("PASS: overlapping writable slots and unallocated actual rejected")
