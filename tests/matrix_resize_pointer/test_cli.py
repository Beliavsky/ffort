"""Check rectangular pointer resizing without flattening the old shape."""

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
    assert actual.stdout.split() == [b"11", b"12", b"99", b"21", b"22", b"99", b"0", b"2", b"3", b"0"], actual

    for case, diagnostic in [
        (source.replace("nullify(q)", "q => p"), "pointer target"),
        (source.replace("associated(q,q)", "associated(q,p)", 1), "itself"),
        (source.replace("old(1:keep_rows,1:keep_cols)", "old(1:keep_rows,1:keep_cols:1)"), "pointer"),
        (source.replace("    deallocate(old)", "    return"), "must deallocate"),
    ]:
        program.write_text(case)
        actual = run(args.candidate.resolve(), program)
        assert actual.returncode and diagnostic in actual.stderr.decode().lower(), actual
print("PASS private rank-two resize, intersection preservation, axis-specific zero extents, and guards")
