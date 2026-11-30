"""Check positional and keyword UNPACK, shape, type, and extent."""

import argparse
from pathlib import Path
import subprocess
import tempfile


parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("--candidate", type=Path, required=True)
parser.add_argument("--gnu", type=Path, required=True)
args = parser.parse_args()
source = Path(__file__).with_name("case.f90").read_text()
with tempfile.TemporaryDirectory() as work:
    program = Path(work) / "case.f90"
    reference = Path(work) / "reference.exe"

    def run(*argv):
        return subprocess.run(argv, cwd=work, capture_output=True, timeout=30)

    program.write_text(source)
    build = run(args.gnu.resolve(), "-std=f2018", "-fcheck=all", program, "-o", reference)
    assert not build.returncode, build
    expected, actual = run(reference), run(args.candidate.resolve(), program)
    assert not expected.returncode and not actual.returncode and expected.stdout == actual.stdout, (expected, actual)
    assert actual.stdout.split() == [
        b"4", b"12", b"8", b"14", b"15", b"12", b"5", b"-1", b"-1", b"9", b"0", b"3",
        b"3.0", b"1.0", b"2.0", b"xy--ab", b"T", b"F", b"4.0", b"-2.0", b"4.0", b"ok??", b"2",
    ], actual
    for old, new, diagnostic in [
        ("field=field,", "field=field_bad,", "shape does not conform"),
        ("vector=v)", "vector=v(1:2))", "fewer elements"),
        ("mask=mask,", "mask=.true.,", "logical array mask"),
        ("field=field,", "field=1.0,", "same-type"),
        ("character(2) :: text", "character(3) :: text", "lengths differ"),
    ]:
        program.write_text(source.replace(old, new))
        actual = run(args.candidate.resolve(), program)
        assert actual.returncode and diagnostic in actual.stderr.decode().lower(), actual
print("PASS UNPACK for intrinsic types and rank-one/two/three masks, GNU exact")
