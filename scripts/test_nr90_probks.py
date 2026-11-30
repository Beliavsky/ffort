"""Compare unchanged PROBKS and KSTWO with independently authored probes."""
import argparse
from pathlib import Path
import subprocess
import tempfile

from nr90_reference import extract

SCALAR = """
program witness
    implicit none
    call report(0.0)
    call report(0.5)
    call report(1.0)
    call report(2.0)
end program

subroutine report(x)
    use nr, only: probks
    implicit none
    real, intent(in) :: x
    real :: p
    p = probks(x)
    print '(es18.9)', p
end subroutine
"""

TWO = """
program witness
    use nr, only: kstwo
    implicit none
    real :: x(4),y(3),a(4),b(4),d,p
    x=[5.,0.,2.,1.]
    y=[7.,3.,4.]
    a=[3.,0.,2.,1.]
    b=[7.,5.,6.,4.]
    call kstwo(x,y,d,p)
    print '(2es18.9)',d,p
    if (any(x/=[5.,0.,2.,1.]).or.any(y/=[7.,3.,4.])) error stop 1
    call kstwo(y,x,d,p)
    print '(2es18.9)',d,p
    if (any(x/=[5.,0.,2.,1.]).or.any(y/=[7.,3.,4.])) error stop 2
    call kstwo(a,b,d,p)
    print '(2es18.9)',d,p
    if (any(a/=[3.,0.,2.,1.]).or.any(b/=[7.,5.,6.,4.])) error stop 3
end program
"""

EXPECTED_SCALAR = [b"1.000000000E+00", b"9.639452696E-01", b"2.699996531E-01", b"6.709252484E-04"]
EXPECTED_TWO = [b"7.500000000E-01", b"1.520263255E-01", b"7.500000000E-01", b"1.520263255E-01",
                b"1.000000000E+00", b"1.106563769E-02"]


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("archive", type=Path)
    p.add_argument("--gnu", required=True)
    p.add_argument("--candidate", type=Path)
    cases = p.add_mutually_exclusive_group()
    cases.add_argument("--gnu-kstwo", action="store_true", help="test KSTWO with GNU only")
    cases.add_argument("--kstwo", action="store_true", help="also test KSTWO with the candidate")
    args = p.parse_args()
    if args.kstwo and not args.candidate:
        p.error("--kstwo requires --candidate")
    with tempfile.TemporaryDirectory(prefix="nr90-probks-") as work:
        root = Path(work)
        extract(args.archive.resolve(), root)
        recipes = root / "f90/recipes"
        src = root / "witness.f90"
        exe = root / "reference.exe"
        common = [recipes / (name+".f90") for name in ("nrtype", "nrutil", "nr", "probks")]

        def run(*cmd):
            return subprocess.run(cmd, cwd=root, capture_output=True, timeout=60)

        def baseline(probe, srcs, expected):
            src.write_text(probe, encoding="ascii")
            b = run(args.gnu, "-std=legacy", "-O0", "-fcheck=all", *srcs, src, "-o", exe)
            assert b.returncode == 0, b
            ref = run(exe)
            assert ref.returncode == 0 and ref.stdout.split() == expected, ref
            return ref.stdout

        reference = baseline(SCALAR, common, EXPECTED_SCALAR)
        if args.candidate:
            cand = run(args.candidate.resolve(), *common, src)
            assert cand.returncode == 0 and cand.stdout == reference, cand
        print("PASS unchanged PROBKS using scoped USE ONLY",
              "(GNU and FortFront)" if args.candidate else "(GNU reference only)")
        if args.gnu_kstwo or args.kstwo:
            original = common + [recipes / (name + ".f90") for name in ("indexx", "kstwo", "sort2")]
            reference = baseline(TWO, original, EXPECTED_TWO)
            if args.kstwo:
                cand = run(args.candidate.resolve(), *original, src)
                assert cand.returncode == 0 and cand.stdout == reference, (cand, reference)
            print("PASS unchanged KSTWO: ECDF gap, reversal, disjoint case, unchanged inputs",
                  "(GNU and FortFront)" if args.kstwo else "(GNU reference only)")


if __name__ == "__main__":
    main()
