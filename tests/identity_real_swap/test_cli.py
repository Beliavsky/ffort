"""Elide only proven pure swaps with two identical staged REAL footprints."""
import argparse
from pathlib import Path
import subprocess
import tempfile

parser = argparse.ArgumentParser()
parser.add_argument("--candidate", required=True, type=Path)
parser.add_argument("--gnu", required=True, type=Path)
args = parser.parse_args()
source = Path(__file__).with_name("case.f90").read_text()


def run(argv, wd, good=True):
    r = subprocess.run(argv, cwd=wd, capture_output=True, timeout=20)
    assert (r.returncode == 0) == good, r
    assert b"Backtrace" not in r.stderr, r
    return r


with tempfile.TemporaryDirectory() as wd:
    src = Path(wd) / "witness.f90"
    exe = Path(wd) / "reference"
    gnu, ff = args.gnu.resolve(), args.candidate.resolve()
    # GNU reference avoids the two overlapping calls entirely.
    reference = source.replace("    call exchange(y(i), y(1))\n", "").replace(
        "    call exchange(p(i,:), p(1,:))\n", "")
    src.write_text(reference)
    run([gnu, "-fcheck=all", src, "-o", exe], wd)
    expected = run([exe], wd).stdout
    assert expected.split() == b"4.0 2.0 6.0 1.0 2.0 3.0 4.0".split()
    src.write_text(source)
    run([ff, "--check", src], wd)
    assert run([ff, src], wd).stdout == expected
    for text in [
        source.replace("p(i,:), p(1,:)", "y(1:2), y(2:3)"),
        source.replace(
            "        real :: temp\n", "        real :: temp\n        print *, 'observable'\n"),
    ]:
        assert text != source
        src.write_text(text)
        rejected = run([ff, src], wd, good=False)
        assert b"overlapping actual arguments" in rejected.stderr
        assert b"observable" not in rejected.stdout
