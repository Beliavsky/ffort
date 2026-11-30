"""Compare unchanged RAN1 scalar draws inside two checked contained writer calls."""
import argparse
from pathlib import Path
import subprocess
import tempfile

from nr90_reference import extract


DRIVER = """program witness
    use ran_state, only: ran_seed
    implicit none
    real :: answer, best
    best=10.0
    call ran_seed(sequence=64)
    call relay(answer, best)
    print '(2es17.8)', answer,best
    call relay(answer, best)
    print '(2es17.8)', answer,best
end program

subroutine relay(answer,best)
    use nr, only: ran1
    implicit none
    real, intent(out) :: answer
    real, intent(inout) :: best
    call worker()
contains
    subroutine worker()
        real :: value
        value = trial(2.0)
        answer = value
    end subroutine
    real function trial(step)
        real, intent(in) :: step
        real :: draw
        call ran1(draw)
        best = best - draw
        trial = best + step
    end function
end subroutine
"""


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("archive", type=Path)
    parser.add_argument("--candidate", required=True, type=Path)
    parser.add_argument("--gnu", required=True)
    args = parser.parse_args()
    with tempfile.TemporaryDirectory(prefix="nr90-writer-ran1-") as tmp:
        root = Path(tmp)
        extract(args.archive.resolve(), root)
        files = [root / "f90" / "recipes" / (name + ".f90")
                 for name in ("nrtype", "nrutil", "nr", "ran_state", "ran1")]
        driver = root / "driver.f90"
        driver.write_text(DRIVER)
        files.append(driver)
        exe = root / "reference"

        def run(*argv):
            result = subprocess.run(argv, cwd=root, capture_output=True, timeout=90)
            assert result.returncode == 0 and not result.stderr, result
            return result.stdout

        run(args.gnu, "-O0", "-fwrapv", "-fcheck=all", "-ffpe-trap=invalid,zero,overflow", *files, "-o", exe)
        reference = run(exe).split()
        ffort = args.candidate.resolve()
        run(ffort, "--check", *files)
        candidate = run(ffort, "--wrap-int32", *files).split()
        assert len(candidate) == len(reference) == 4
        assert candidate == reference, (candidate, reference)
        print("PASS: unchanged RAN1 scalar draws and parent scalar copyout match gfortran")


if __name__ == "__main__":
    main()
