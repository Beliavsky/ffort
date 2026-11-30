"""Compare both masks of the unchanged Numerical Recipes F90 BESSJ0 vector function."""
import argparse
import math
from pathlib import Path
import subprocess
import tempfile

from nr90_reference import extract


DRIVER = """program test_bessel
    use nr, only: bessj0
    implicit none
    real :: x(5), y(5)
    x = [0.0, 1.0, -3.0, 8.0, 12.0]
    y = bessj0(x)
    write (*, '(5es18.9)') y
end program
"""


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("archive", type=Path)
    parser.add_argument("--candidate", required=True, type=Path)
    parser.add_argument("--gnu", required=True)
    args = parser.parse_args()
    with tempfile.TemporaryDirectory(prefix="nr90-bessj0-") as tmp:
        root = Path(tmp)
        extract(args.archive.resolve(), root)
        files = [root / "f90" / "recipes" / (name + ".f90")
                 for name in ("nrtype", "nrutil", "nr", "bessj0")]
        driver = root / "driver.f90"
        driver.write_text(DRIVER)
        files.append(driver)
        exe = root / "reference"

        def run(*argv):
            result = subprocess.run(argv, cwd=root, capture_output=True, timeout=90)
            assert result.returncode == 0 and not result.stderr, result
            return result.stdout

        run(args.gnu, "-fcheck=all", "-ffpe-trap=invalid,zero,overflow", *files, "-o", exe)
        expected = list(map(float, run(exe).split()))
        ffort = args.candidate.resolve()
        run(ffort, "--check", *files)
        actual = list(map(float, run(ffort, *files).split()))
        assert len(actual) == len(expected) == 5
        assert all(math.isclose(a, b, rel_tol=5e-7, abs_tol=1e-8)
                   for a, b in zip(actual, expected)), (actual, expected)
        print("PASS: unchanged BESSJ0 vector matches gfortran at all five points")


if __name__ == "__main__":
    main()
