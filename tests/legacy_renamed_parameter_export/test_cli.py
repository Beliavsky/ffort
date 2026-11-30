"""Compare direct explicit re-export of a renamed INTEGER PARAMETER."""
import argparse
from pathlib import Path
import subprocess
import tempfile

parser = argparse.ArgumentParser()
parser.add_argument("--candidate", type=Path, required=True)
parser.add_argument("--gnu", type=Path, required=True)
args = parser.parse_args()
ffort, gnu = args.candidate.resolve(), args.gnu.resolve()
code = Path(__file__).with_name("case.f90").read_text()


def run(*args):
    return subprocess.run(args, cwd=source.parent, capture_output=True, text=True, timeout=60)


with tempfile.TemporaryDirectory() as work:
    source = Path(work, "facade.f90")
    same_name = code.replace("wp => dp", "dp").replace("wp", "dp")
    for case in [
        code,
        same_name,
        code.replace("use facade, only : wp", "use facade"),
        code.replace("selected_real_kind(15, 307)", "selected_real_kind(6, 37)"),
    ]:
        source.write_text(case)
        compiled = run(gnu, "-std=f2018", "-fcheck=all", source, "-o", "gnu")
        assert compiled.returncode == 0, compiled.stderr
        ref, check, got = run("./gnu"), run(ffort, "--check", source), run(ffort, source)
        assert ref.returncode == check.returncode == got.returncode == 0, (ref, check, got)
        assert got.stdout == ref.stdout == "    1.25\n", (ref, got)

    for invalid in [
        code.replace("    public :: dp\n", ""),
        code.replace("integer, parameter :: dp = selected_real_kind(15, 307)", "integer :: dp = 8"),
        code.replace("    print '(f8.2)'", "    wp = 4\n    print '(f8.2)'"),
        code.replace("use facade, only : wp", "use facade, only : wp, dp"),
        code.replace("module facade\n", """module other
    implicit none
    integer, parameter :: wp = 4
end module other
module facade
    use other
""", 1),
    ]:
        source.write_text(invalid)
        got = run(ffort, "--check", source)
        assert got.returncode != 0, (invalid, got)
print("PASS renamed public INTEGER parameter and access controls")
