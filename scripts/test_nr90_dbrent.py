"""Verify the unchanged Numerical Recipes DBRENT routine against gfortran."""
import argparse
from pathlib import Path
import subprocess
import tempfile

from nr90_reference import extract


DRIVER = """program check_two_targets
    use nr, only: dbrent
    implicit none
    interface
        function objective_a(t)
            real, intent(in) :: t
            real :: objective_a
        end function
        function derivative_a(t)
            real, intent(in) :: t
            real :: derivative_a
        end function
        function objective_b(t)
            real, intent(in) :: t
            real :: objective_b
        end function
        function derivative_b(t)
            real, intent(in) :: t
            real :: derivative_b
        end function
    end interface
    real :: a, b, x, y
    a = dbrent(0., 1.5, 3., objective_a, derivative_a, 1.e-5, x)
    b = dbrent(xmin=y, dbrent_dfunc=derivative_a, tol=1.e-5, func=objective_a, cx=3., ax=0., bx=1.5)
    if (a /= b .or. x /= y) error stop 1
    print '(2f14.8)', a, x
    a = dbrent(0., 1.5, 3., objective_b, derivative_b, 1.e-5, x)
    b = dbrent(xmin=y, dbrent_dfunc=derivative_b, tol=1.e-5, func=objective_b, cx=3., ax=0., bx=1.5)
    if (a /= b .or. x /= y) error stop 2
    print '(2f14.8)', a, x
end program
function objective_a(t)
    implicit none
    real, intent(in) :: t
    real :: objective_a
    objective_a = (t-1.25)**2+3.
end function
function derivative_a(t)
    implicit none
    real, intent(in) :: t
    real :: derivative_a
    derivative_a = 2.*(t-1.25)
end function
function objective_b(t)
    implicit none
    real, intent(in) :: t
    real :: objective_b
    objective_b = (t-1.75)**2+7.
end function
function derivative_b(t)
    implicit none
    real, intent(in) :: t
    real :: derivative_b
    derivative_b = 2.*(t-1.75)
end function
"""


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("archive", type=Path)
    parser.add_argument("--candidate", required=True, type=Path)
    parser.add_argument("--gnu", required=True)
    args = parser.parse_args()
    with tempfile.TemporaryDirectory(prefix="nr90-dbrent-") as tmp:
        root = Path(tmp)
        extract(args.archive.resolve(), root)
        recipes = root / "f90" / "recipes"
        driver = root / "quadratics.f90"
        driver.write_text(DRIVER)
        files = [recipes / (name + ".f90") for name in ("nrtype", "nrutil", "nr", "dbrent")] + [driver]
        ffort, ref = args.candidate.resolve(), root / "reference.exe"

        def run(*argv, success=True):
            r = subprocess.run(argv, cwd=root, capture_output=True, timeout=90)
            if success:
                assert r.returncode == 0 and not r.stderr, r
            else:
                assert r.returncode != 0 and r.stderr, r
            return r.stdout.replace(bytes([13, 10]), bytes([10]))

        run(args.gnu, "-O0", "-fcheck=all", "-ffpe-trap=invalid,zero,overflow", *files, "-o", ref)
        want = run(ref)
        assert want.split() == [b"3.00000000", b"1.25000000", b"7.00000000", b"1.75000000"], want
        run(ffort, "--check", *files)
        assert run(ffort, *files) == want
        driver.write_text(DRIVER.replace("dbrent_dfunc=", "dfunc=", 1))
        run(ffort, "--check", *files, success=False)
        print("PASS: unchanged DBRENT values and minimizers match gfortran for both call forms and targets")


if __name__ == "__main__":
    main()
