"""Compare the original NR poly_rc and poly_cc routines without editing them."""

import argparse
from pathlib import Path
import re
import subprocess
import tempfile

from nr90_reference import abort_markers, extract
from test_nr90_resize import original_procedure


DRIVER = """program compare_complex_polynomials
    use nrtype, only: sp
    use nrutil, only: poly_rc, poly_cc
    implicit none
    complex(sp) :: value, z, cv(9)
    real(sp) :: rv(9)
    integer :: i
    z = (0.0,1.0)
    rv = [1.,2.,3.,4.,5.,6.,7.,8.,9.]
    cv = [(1.,2.),(2.,1.),(3.,4.),(4.,3.),(5.,6.),(6.,5.),(7.,8.),(8.,7.),(9.,10.)]
    do i=0,9
        value=poly_rc(z,rv(1:i))
        print '(2f9.2)',real(value),aimag(value)
        value=poly_cc(z,cv(1:i))
        print '(2f9.2)',real(value),aimag(value)
    end do
end program
"""


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("archive", type=Path)
    p.add_argument("--candidate", required=True, type=Path)
    p.add_argument("--gnu", default="gfortran")
    p.add_argument("--whole-module", action="store_true", help="Use the complete untouched nrutil module")
    a = p.parse_args()
    with tempfile.TemporaryDirectory(prefix="nr90-poly-complex-") as temp:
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
            + b"".join(original_procedure(src, name) for name in ("poly_rc", "poly_cc"))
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
                or len(actual.stdout.splitlines()) != 20
                or abort_markers(expected.stdout, expected.stderr, actual.stdout, actual.stderr)):
            p.exit(1, f"complex polynomial output differs: GNU={expected!r}, ffort={actual!r}\n")
        print("PASS original poly_rc and poly_cc, GNU exact for zero, Horner, and pairwise cases")


if __name__ == "__main__":
    main()
