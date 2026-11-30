"""Check live direct scalar USE associations in standalone subroutines."""
import argparse
from pathlib import Path
import subprocess
import tempfile

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("--candidate", required=True)
parser.add_argument("--gnu", required=True)
args = parser.parse_args()
source = Path(__file__).with_name("live-scalars.f90").read_text(encoding="ascii")
use = "use shared_state, only: phase, current, last, ready, initialize"

with tempfile.TemporaryDirectory() as temp:
    path = Path(temp, "live-scalars.f90")

    def run(*argv):
        return subprocess.run(argv, cwd=temp, capture_output=True, text=True, timeout=60)

    def set_source(content):
        path.write_text(content, encoding="ascii")

    set_source(source)
    built = run(args.gnu, "-std=f2018", "-fcheck=all", path, "-o", "gnu")
    assert built.returncode == 0, built
    gnu, candidate = run("./gnu"), run(args.candidate, path)
    assert gnu.returncode == candidate.returncode == 0, (gnu, candidate)
    assert gnu.stdout == candidate.stdout, (gnu, candidate)
    assert candidate.stdout.split() == ["3.5", "5.5", "5.5"], candidate

    # No initialization at entry. In this variation the imported REAL never
    # gets defined; its live definition bit must still be checked on read.
    set_source(source.replace("    if(phase==0) call initialize()", "")
               .replace("    if(.not.ready) error stop 1", ""))
    candidate = run(args.candidate, path)
    assert candidate.returncode != 0 and "uninitialized" in candidate.stderr.lower(), candidate

    invalid = [
        (source.replace(use, use + ", hidden"), "supported direct public entity"),
        (source.replace("public :: phase,", "public :: raw, phase,")
         .replace(use, use + ", raw"), "supported direct public entity"),
        (source.replace("public :: phase,", "public :: array, phase,")
         .replace(use, use + ", array"), "supported direct public entity"),
        (source.replace(use, "use shared_state"), "use"),
        (source
         .replace("real, intent(out) :: result", "real, intent(out) :: result\n    real :: last", 1), "conflict"),
        (source.replace("    use shared_state, only: last\n", ""), "last"),
    ]
    for content, diagnostic in invalid:
        set_source(content)
        candidate = run(args.candidate, "--check", path)
        assert candidate.returncode != 0 and diagnostic in candidate.stderr.lower(), candidate
