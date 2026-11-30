"""Compare local COMPLEX allocatable work arrays with GNU."""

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
    assert actual.stdout.split() == [b"7.00", b"1.00", b"1.00", b"-1.00", b"-7.00", b"5.00", b"0", b"1", b"3"], actual

    for case, diagnostic in [
        (source.replace("    t = (5.0_8,7.0_8)\n", ""), "uninitialized"),
        (source.replace("m(2,2)), aimag", "m(3,2)), aimag"), "bounds"),
        (source.replace("allocatable :: m", "allocatable, target :: m"), "private local"),
    ]:
        program.write_text(case)
        actual = run(args.candidate.resolve(), program)
        assert actual.returncode and diagnostic in actual.stderr.decode().lower(), actual
    program.write_text("""program capacity
    implicit none
    complex, allocatable :: work(:,:,:)
    integer :: stat
    allocate(work(1001,1001,1), stat=stat)
    if (stat == 0 .or. allocated(work)) error stop 'cap broken'
end program
""")
    actual = run(args.candidate.resolve(), program)
    assert not actual.returncode, actual
print("PASS local COMPLEX allocation for ranks 1–3, GNU exact, plus guard cases")
