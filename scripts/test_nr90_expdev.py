"""Compare unchanged NR90 EXPDEV scalar and vector calls to the GNU reference."""

import argparse
from pathlib import Path
import subprocess
import tempfile

from nr90_reference import extract

PROBE = """
program drive
    use nrtype, only: sp
    use nr, only: expdev
    use ran_state, only: ran_seed
    implicit none
    real(sp) :: first, v(5), partial(2), empty(0)
    call ran_seed(sequence=85)
    call expdev(first)
    call expdev(v)
    call expdev(empty)
    call expdev(partial)
    print '(e18.10)', first
    print '(5e18.10)', v
    print '(2e18.10)', partial
end program
"""


def main():
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("archive", type=Path)
    cli.add_argument("--gnu", required=True)
    cli.add_argument("--candidate", required=True, type=Path)
    args = cli.parse_args()
    with tempfile.TemporaryDirectory(prefix="nr90-expdev-") as work:
        root = Path(work)
        extract(args.archive.resolve(), root)
        recipes = root / "f90/recipes"
        source = root / "probe.f90"
        source.write_text(PROBE, encoding="ascii")
        originals = [recipes / (name + ".f90") for name in ("nrtype", "nrutil", "nr", "expdev", "ran_state", "ran1")]
        exe = root / "gnu.exe"

        def run(*argv):
            return subprocess.run(argv, cwd=root, capture_output=True, timeout=60)

        built = run(args.gnu, "-std=legacy", "-O0", "-fwrapv", "-fcheck=all", *originals, source, "-o", exe)
        assert built.returncode == 0, built
        gnu = run(exe)
        candidate = run(args.candidate.resolve(), "--wrap-int32", *originals, source)
        assert gnu.returncode == candidate.returncode == 0, (gnu, candidate)
        assert gnu.stdout == candidate.stdout, (gnu, candidate)
        assert [len(line.split()) for line in candidate.stdout.splitlines()] == [1, 5, 2]
        print("PASS unchanged EXPDEV: scalar, grown vector, empty vector and shorter vector match gfortran")


if __name__ == "__main__":
    main()
