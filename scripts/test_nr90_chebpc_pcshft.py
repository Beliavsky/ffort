"""Compare unchanged CHEBPC and PCSHFT on exact binary32 coefficients."""
import argparse
from pathlib import Path
import subprocess
import tempfile

from nr90_reference import extract


DRIVER = """program coefficient_test
    use nr, only: chebpc, pcshft
    implicit none
    real :: c(4), d(4), x(3), y(3)
    c = [11., 1., 2.5, 1.]
    d = chebpc(c)
    print '(4f9.2)', d
    d = chebpc([11., c(2), 5./2., 1.])
    print '(4f9.2)', d
    call pcshft(2., 6., d)
    print '(4f9.2)', d
    x = [2., 4., 6.]
    y = ((d(4)*x + d(3))*x + d(2))*x + d(1)
    print '(3f9.2)', y
end program
"""

EXPECTED = (
    b"     3.00    -2.00     5.00     4.00\n"
    b"     3.00    -2.00     5.00     4.00\n"
    b"    -5.00    13.00    -4.75     0.50\n"
    b"     6.00     3.00    10.00\n"
)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("archive", type=Path)
    parser.add_argument("--candidate", required=True, type=Path)
    parser.add_argument("--gnu", required=True)
    args = parser.parse_args()

    with tempfile.TemporaryDirectory(prefix="nr90-chebpc-pcshft-") as tmp:
        root = Path(tmp)
        extract(args.archive.resolve(), root)
        recipes = root / "f90" / "recipes"
        files = [recipes / (name + ".f90") for name in ("nrtype", "nrutil", "nr", "chebpc", "pcshft")]
        driver = root / "coefficient_test.f90"
        driver.write_text(DRIVER)
        files.append(driver)
        reference = root / "reference.exe"

        def run(*argv):
            result = subprocess.run(argv, cwd=root, capture_output=True, timeout=120)
            assert result.returncode == 0 and not result.stderr, result
            return result.stdout.replace(b"\r\n", b"\n")

        run(args.gnu, "-O0", "-fcheck=all", "-ffpe-trap=invalid,zero,overflow", *files, "-o", reference)
        expected = run(reference)
        assert expected == EXPECTED, expected
        ffort = args.candidate.resolve()
        run(ffort, "--check", *files)
        assert run(ffort, *files) == expected
        print("PASS: unchanged CHEBPC and PCSHFT match gfortran for exact coefficients and evaluation")


if __name__ == "__main__":
    main()
