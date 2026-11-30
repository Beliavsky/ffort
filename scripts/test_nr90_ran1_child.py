"""Compare two calls to unchanged RAN1 through an inherited vector OUT generic."""
import argparse
from pathlib import Path
import subprocess
import tempfile

from nr90_reference import extract


DRIVER = """module relay_api
    implicit none
    interface
        subroutine download_draws(observed)
            real, intent(inout) :: observed(:)
        end subroutine
    end interface
end module

program verify_rng
    use relay_api, only: download_draws
    use ran_state, only: ran_seed
    implicit none
    real :: values(4)
    values=0.0
    call ran_seed(sequence=64)
    call download_draws(values)
    write (*, '(4es17.8)') values
    call download_draws(values)
    write (*, '(4es17.8)') values
end program

subroutine download_draws(observed)
    use nr, only: ran1
    implicit none
    real, intent(inout) :: observed(:)
    call inside()
contains
    subroutine inside()
        real :: scratch(size(observed))
        call ran1(scratch)
        observed(:)=scratch
    end subroutine
end subroutine
"""


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("archive", type=Path)
    parser.add_argument("--candidate", required=True, type=Path)
    parser.add_argument("--gnu", required=True)
    args = parser.parse_args()
    with tempfile.TemporaryDirectory(prefix="nr90-child-ran1-") as tmp:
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
        assert len(candidate) == len(reference) == 8
        assert candidate == reference, (candidate, reference)
        print("PASS: unchanged RAN1 vector draws match gfortran through two child activations")


if __name__ == "__main__":
    main()
