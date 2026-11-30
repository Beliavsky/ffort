"""Test the original CALDAT recipe in isolation using the user's 2.10a archive.

The source and interface prototype come from the archive. No recipe code or
book data is distributed with the interpreter. This does not run XCALDAT.
"""
import argparse
from pathlib import Path
import re
import subprocess
import tempfile
from nr90_reference import extract

# Independent driver exercises the calendar cutover as well as negative
# Julian day values. Use fixed fields so output comparison is byte-for-byte.
DRIVER = """program compare
    use interface_probe, only: caldat
    implicit none
    integer :: m,d,y,i
    integer, parameter :: inputs(6)=[-700,0,2299160,2299161,2440000,2451545]
    do i=1,size(inputs)
        call caldat(inputs(i),m,d,y)
        print '(4i12)',inputs(i),m,d,y
    end do
end program
"""
EXPECTED = [
    (-700, 1, 31, -4715), (0, 1, 1, -4713), (2299160, 10, 4, 1582),
    (2299161, 10, 15, 1582), (2440000, 5, 23, 1968), (2451545, 1, 1, 2000),
]


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("archive", type=Path)
    p.add_argument("--candidate", type=Path, required=True)
    p.add_argument("--gnu", default="gfortran")
    a = p.parse_args()
    with tempfile.TemporaryDirectory(prefix="nr90-caldat-") as temp:
        root = Path(temp)
        extract(a.archive.resolve(), root)
        recipes = root / "f90/recipes"
        src = (recipes / "nr.f90").read_bytes()
        matches = re.findall(rb"(?ims)(^[ \t]+SUBROUTINE[ \t]+CALDAT\(.*?^[ \t]+END[ \t]+SUBROUTINE[ \t]+CALDAT[ \t]*\r?\n)", src)
        if len(matches) != 1:
            p.exit(2, "expected one CALDAT interface prototype\n")
        scope = root / "interface_probe.f90"
        scope.write_bytes(b"module interface_probe\nimplicit none\ninterface\n" + matches[0] + b"end interface\nend module\n")
        driver = root / "compare.f90"
        driver.write_text(DRIVER, encoding="ascii")
        case = (recipes / "nrtype.f90", scope, recipes / "caldat.f90", driver)
        reference = root / "gnu.exe"
        def run(*args):
            return subprocess.run(args, capture_output=True, cwd=root, timeout=30)
        build = run(a.gnu, "-std=legacy", "-fcheck=all", *case, "-o", reference)
        if build.returncode:
            p.exit(1, build.stderr.decode(errors="replace"))
        native, actual = run(reference), run(a.candidate.resolve(), *case)
        if native.returncode or actual.returncode or native.stdout != actual.stdout:
            p.exit(1, f"CALDAT differs: GNU={native!r}, ffort={actual!r}\n")
        observed = [tuple(map(int, row.split())) for row in actual.stdout.splitlines()]
        if observed != EXPECTED:
            p.exit(1, f"Unexpected calendar dates: {observed!r}\n")
        print("PASS unchanged Numerical Recipes CALDAT, six cases matched GNU exactly")


if __name__ == "__main__":
    main()
