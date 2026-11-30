"""A structured inner EXIT must not invalidate an outer bare DO READ END."""
import argparse
from pathlib import Path
import subprocess
import tempfile

parser = argparse.ArgumentParser()
parser.add_argument("--candidate", required=True, type=Path)
parser.add_argument("--gnu", required=True, type=Path)
args = parser.parse_args()
source = Path(__file__).with_name("case.f90").read_text()


def run(argv, wd, data=b"", good=True):
    r = subprocess.run(argv, cwd=wd, capture_output=True, input=data, timeout=20)
    assert (r.returncode == 0) == good, r
    assert b"Backtrace" not in r.stderr, r
    return r


with tempfile.TemporaryDirectory() as wd:
    src = Path(wd) / "case.f90"
    exe = Path(wd) / "reference"
    src.write_text(source)
    gnu, ff = args.gnu.resolve(), args.candidate.resolve()
    run([gnu, "-fcheck=all", src, "-o", exe], wd)
    run([ff, "--check", src], wd)
    for data, expected in [
        (b"2.0 3\n10.0 1\n", [b"4.0", b"10.0", b"done"]),
        (b"", [b"done"]),
    ]:
        actual = run([ff, src], wd, data)
        reference = run([exe], wd, data)
        assert actual.stdout.split() == reference.stdout.split() == expected, (actual, reference)
    crossed = source.replace("    do\n", "    do i=1,2\n", 1).replace("integer :: bound, i", "integer :: bound, i, j")
    crossed = crossed.replace("do i=1,10", "do j=1,10").replace("if (i==bound)", "if (j==bound)")
    src.write_text(crossed)
    run([ff, "--check", src], wd, good=False)
