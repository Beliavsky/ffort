"""Exercise two successive trials in the unchanged archive AMOEBA routine."""
import argparse
from pathlib import Path
import subprocess
import tempfile

from nr90_reference import extract

DRIVER = """program two_trials
    use nr, only: amoeba
    implicit none
    interface
        function objective(x)
            use nrtype
            implicit none
            real(sp), intent(in) :: x(:)
            real(sp) :: objective
        end function
    end interface
    real :: p(3,2), y(3)
    integer :: iter, i
    p = reshape([8.0, 2.0, 4.0, 2.0, 4.0, 6.0], [3,2])
    y = [68.0, 20.0, 52.0]
    call amoeba(p, y, 1.0, objective, iter)
    write (*, '(i0)') iter
    do i=1,3
        write (*, '(3f8.2)') p(i,1), p(i,2), y(i)
    end do
    write (*, '(2f8.2)') sum(p(:,1)), sum(p(:,2))
end program

function objective(x)
    use nrtype
    implicit none
    real(sp), intent(in) :: x(:)
    real(sp) :: objective
    objective = sum(x**2)
end function
"""
EXPECTED = b"2 2.00 4.00 20.00 5.50 3.50 42.50 4.00 6.00 52.00 11.50 13.50".split()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("archive", type=Path)
    parser.add_argument("--candidate", required=True, type=Path)
    parser.add_argument("--gnu", required=True)
    args = parser.parse_args()

    with tempfile.TemporaryDirectory(prefix="nr90-amoeba-") as tmp:
        root = Path(tmp)
        extract(args.archive.resolve(), root)
        files = [root / "f90" / "recipes" / (name + ".f90")
                 for name in ("nrtype", "nrutil", "nr", "amoeba")]
        driver = root / "driver.f90"
        driver.write_text(DRIVER)
        files.append(driver)
        exe = root / "reference"

        def run(*argv):
            result = subprocess.run(argv, cwd=root, capture_output=True, timeout=90)
            assert result.returncode == 0 and not result.stderr, result
            return result.stdout

        run(args.gnu, "-fcheck=all", "-ffpe-trap=invalid,zero,overflow", *files, "-o", exe)
        expected = run(exe).split()
        assert expected == EXPECTED, expected
        ffort = args.candidate.resolve()
        run(ffort, "--check", *files)
        actual = run(ffort, *files).split()
        assert actual == expected, (expected, actual)
        print("PASS: unchanged AMOEBA two-trial result and copyout match gfortran")


if __name__ == "__main__":
    main()
