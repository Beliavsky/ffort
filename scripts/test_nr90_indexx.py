"""Verify the unmodified Numerical Recipes INDEXx partition and SORT2 payload."""
import argparse
from pathlib import Path
import subprocess
import tempfile

from nr90_reference import extract


SOURCE = """program partition
    use nr, only: indexx, sort2
    implicit none
    integer, parameter :: n = 17
    integer, parameter :: keys(n) = [7,14,4,11,1,8,15,5,12,2,9,16,6,13,3,10,0]
    integer, parameter :: expected(n) = [17,5,10,15,3,8,13,1,6,11,16,4,9,14,2,7,12]
    integer :: ix(n), i, ikeys(n)
    real :: rkeys(n), payload(n)
    ikeys = keys
    rkeys = real(keys)
    call indexx(rkeys, ix)
    print '(17i4)', ix
    if (any(ix /= expected)) error stop 1
    call indexx(index=ix, iarr=ikeys)
    print '(17i4)', ix
    if (any(ix /= expected)) error stop 2
    if (any(ikeys /= keys) .or. any(rkeys /= real(keys))) error stop 3
    do i=1,n
        payload(i) = real(i)
    end do
    call sort2(rkeys,payload)
    print '(17i4)', int(payload)
    if (any(int(payload) /= expected)) error stop 4
    do i=1,n
        if (rkeys(i) /= real(i-1)) error stop 5
    end do
end program
"""
ORDER = b"17 5 10 15 3 8 13 1 6 11 16 4 9 14 2 7 12".split()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("archive", type=Path)
    parser.add_argument("--gnu", required=True)
    parser.add_argument("--candidate", type=Path)
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--direct-only", action="store_true")
    mode.add_argument("--full-driver", action="store_true", help="also test unchanged XSORT2 with TARRAY.DAT")
    args = parser.parse_args()
    with tempfile.TemporaryDirectory(prefix="nr90-indexx-") as work:
        root = Path(work)
        extract(args.archive.resolve(), root)
        recipes = root / "f90/recipes"
        files = [recipes / (name + ".f90") for name in ("nrtype", "nrutil", "nr", "indexx")]
        src = root / "witness.f90"
        exe = root / "reference.exe"
        if args.direct_only:
            witness = SOURCE[:SOURCE.index("    do i=1,n")] + "end program\n"
            witness = witness.replace("indexx, sort2", "indexx")
        else:
            witness = SOURCE
            files.append(recipes / "sort2.f90")
        src.write_text(witness, encoding="ascii")

        def run(*cmd, cwd=root, stdin=None):
            return subprocess.run(cmd, cwd=cwd, input=stdin, capture_output=True, timeout=90)

        built = run(args.gnu, "-O0", "-fcheck=all", *files, src, "-o", exe)
        assert built.returncode == 0, built
        reference = run(exe)
        assert reference.returncode == 0, reference
        assert reference.stdout.split() == ORDER * (2 if args.direct_only else 3), reference
        if args.candidate:
            candidate = run(args.candidate.resolve(), *files, src)
            assert candidate.returncode == 0 and candidate.stdout == reference.stdout, (candidate, reference)
        print("PASS unchanged INDEXx REAL and INTEGER partition"
              + ("" if args.direct_only else " and SORT2 key/payload permutation")
              + (" (GNU and FortFront)" if args.candidate else " (GNU only)"))

        if args.full_driver:
            example = root / "f90/examples/xsort2.f90"
            data = next(p for p in (root / "f90/data").iterdir() if p.name.upper() == "TARRAY.DAT")
            original = files + [example]
            built = run(args.gnu, "-O0", "-fcheck=all", *original, "-o", exe)
            assert built.returncode == 0, built
            reference = run(exe, cwd=data.parent, stdin=b"\n")
            assert reference.returncode == 0 and len(reference.stdout.splitlines()) == 45, reference
            if args.candidate:
                ff = args.candidate.resolve()
                checked = run(ff, "--check", *original)
                assert checked.returncode == 0, checked
                candidate = run(ff, "--resource", f"TARRAY.DAT={data}", *original, stdin=b"\n")
                assert candidate.returncode == 0 and candidate.stdout == reference.stdout, (candidate, reference)
            print("PASS unchanged XSORT2 with original TARRAY data and a RETURN input"
                  + (" (GNU and FortFront)" if args.candidate else " (GNU only)"))


if __name__ == "__main__":
    main()
