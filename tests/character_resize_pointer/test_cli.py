"""Check private one-byte pointer resizing and keep ordinary aliases rejected."""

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
    assert actual.stdout.split() == [b"65", b"32", b"0", b"122", b"33"], actual

    for case, diagnostic in [
        (source.replace("nullify(q)", "q => p"), "cannot alias"),
        (source.replace("character(1), pointer :: p(:), q(:)", "character(2), pointer :: p(:), q(:)"), "pointer"),
        (source.replace("character(1), pointer :: p(:), q(:)", "character(:), pointer :: p(:), q(:)"), "pointer"),
        (source.replace("    p(4) = 'z'\n", ""), "uninitialized"),
    ]:
        program.write_text(case)
        actual = run(args.candidate.resolve(), program)
        assert actual.returncode and diagnostic in actual.stderr.decode().lower(), actual
print("PASS private CHARACTER(1) resize, byte preservation, zero extent, and ownership guards")
