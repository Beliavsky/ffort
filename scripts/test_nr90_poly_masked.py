"""Compare the original single/double precision masked NR polynomial routines."""

import argparse
from pathlib import Path
import re
import subprocess
import tempfile

from nr90_reference import abort_markers, extract
from test_nr90_resize import original_procedure


DRIVER = """program masked_polynomial_cases
    use nrtype, only: sp, dp
    use nrutil, only: poly_msk_rrv, poly_msk_ddv
    implicit none
    real(sp) :: x(6), coeff(3)
    real(dp) :: xd(6), cd(3)
    logical :: mixed(6)
    x = [-2.,-1.,0.,1.,2.,3.]
    coeff = [1.,2.,4.]
    mixed = [.false.,.true.,.false.,.true.,.true.,.false.]
    xd = real(x,kind=dp)
    cd = real(coeff,kind=dp)
    print '(6f9.2)',poly_msk_rrv(x,coeff,mixed)
    print '(6f9.2)',poly_msk_ddv(xd,cd,mixed)
    mixed = .false.
    print '(6f9.2)',poly_msk_rrv(x,coeff,mixed)
    print '(6f9.2)',poly_msk_ddv(xd,cd,mixed)
    mixed = .true.
    print '(6f9.2)',poly_msk_rrv(x,coeff,mixed)
    print '(6f9.2)',poly_msk_ddv(xd,cd,mixed)
end program
"""


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("archive", type=Path)
    p.add_argument("--candidate", required=True, type=Path)
    p.add_argument("--gnu", default="gfortran")
    p.add_argument("--whole-module", action="store_true", help="Use the complete untouched nrutil module")
    a = p.parse_args()
    with tempfile.TemporaryDirectory(prefix="nr90-poly-masked-") as temp:
        root = Path(temp)
        extract(a.archive.resolve(), root)
        recipes = root / "f90/recipes"
        src = (recipes / "nrutil.f90").read_bytes()
        par = re.search(rb"(?im)^[ \t]*integer[^\r\n]*::[ \t]*NPAR_POLY[ \t]*=[ \t]*[0-9]+[^\r\n]*\r?\n", src)
        if not par:
            p.exit(1, "missing original NPAR_POLY declaration\n")
        narrowed = root / "nrutil_slice.f90"
        narrowed.write_bytes(
            b"module nrutil\nuse nrtype\nimplicit none\n" + par[0] + b"contains\n"
            + b"".join(original_procedure(src, name) for name in ("poly_rr", "poly_dd", "poly_rrv", "poly_ddv", "poly_msk_rrv", "poly_msk_ddv"))
            + b"end module nrutil\n"
        )
        driver = root / "cases.f90"
        driver.write_text(DRIVER, encoding="ascii")
        case = (recipes / "nrtype.f90", recipes / "nrutil.f90" if a.whole_module else narrowed, driver)
        exe = root / "reference.exe"

        def run(*argv):
            return subprocess.run(argv, capture_output=True, cwd=root, timeout=30)

        build = run(a.gnu, "-std=legacy", "-fcheck=all", *case, "-o", exe)
        if build.returncode:
            p.exit(1, build.stderr.decode(errors="replace"))
        expected, actual = run(exe), run(a.candidate.resolve(), *case)
        if (expected.returncode or actual.returncode or expected.stdout != actual.stdout
                or len(actual.stdout.splitlines()) != 6
                or abort_markers(expected.stdout, expected.stderr, actual.stdout, actual.stderr)):
            p.exit(1, f"masked polynomial output differs: GNU={expected!r}, ffort={actual!r}\n")
        module = "whole original nrutil module" if a.whole_module else "extracted unchanged definitions"
        print(f"PASS original masked polynomials, GNU exact on mixed, all-false, and all-true masks ({module})")


if __name__ == "__main__":
    main()
