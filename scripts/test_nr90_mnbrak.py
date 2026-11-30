"""Verify the unchanged Numerical Recipes MNBRAK routine against gfortran."""
import argparse
from pathlib import Path
import subprocess
import tempfile

from nr90_reference import extract


DRIVER = """program compare_bracket
    use nr, only: mnbrak
    implicit none
    interface
        function quadratic(t)
            use nrtype
            real(sp), intent(in) :: t
            real(sp) :: quadratic
        end function
    end interface
    real :: a,b,c,fa,fb,fc
    a=0.0
    b=1.0
    call mnbrak(a,b,c,fa,fb,fc,quadratic)
    if (fb>fa.or.fb>fc.or.(b-a)*(c-b)<=0.) error stop 1
    print '(6es17.8)', a,b,c,fa,fb,fc
    a=1.0
    b=0.0
    call mnbrak(func=quadratic, fc=fc, fb=fb, fa=fa, cx=c, bx=b, ax=a)
    if (fb>fa.or.fb>fc.or.(b-a)*(c-b)<=0.) error stop 2
    print '(6es17.8)', a,b,c,fa,fb,fc
end program
function quadratic(t)
    use nrtype
    implicit none
    real(sp), intent(in) :: t
    real(sp) :: quadratic
    quadratic = (t-20.0)**2+3.0
end function
"""


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("archive", type=Path)
    parser.add_argument("--candidate", required=True, type=Path)
    parser.add_argument("--gnu", required=True)
    args = parser.parse_args()
    with tempfile.TemporaryDirectory(prefix="nr90-mnbrak-") as tmp:
        root = Path(tmp)
        extract(args.archive.resolve(), root)
        recipes = root / "f90" / "recipes"
        driver = root / "bracket.f90"
        driver.write_text(DRIVER)
        files = [recipes / (name + ".f90") for name in ("nrtype", "nrutil", "nr", "mnbrak")] + [driver]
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
        rows = [tuple(map(float, line.split())) for line in want.splitlines()]
        assert len(rows) == 2 and rows[0] == rows[1], rows
        a, b, c, fa, fb, fc = rows[0]
        assert a < b < c and abs(b - 20.) < 0.001 and fb == 3. and fb < min(fa, fc), rows
        run(ffort, "--check", *files)
        assert run(ffort, *files) == want

        # The scalar result is a value expression, never an OUT actual.
        relay = root / "invalid_relay.f90"
        relay.write_text((recipes / "mnbrak.f90").read_text().replace(
            "INTENT(IN) :: d", "INTENT(INOUT) :: d"
        ))
        run(ffort, "--check", *files[:-2], relay, driver, success=False)
        driver.write_text(DRIVER.replace("a,b,c,fa,fb,fc,quadratic", "a,b,c,fa,fa,fc,quadratic"))
        run(ffort, "--check", *files, success=False)
        driver.write_text(DRIVER.replace(
            "    quadratic = (t-20.0)**2+3.0",
            "    print *, t\n    quadratic = (t-20.0)**2+3.0",
        ))
        run(ffort, "--check", *files, success=False)
        print("PASS: unchanged MNBRAK matches gfortran and rejects invalid writable actuals")


if __name__ == "__main__":
    main()
