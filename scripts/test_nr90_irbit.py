"""Check the unchanged Numerical Recipes bit generators against gfortran."""
import argparse
from pathlib import Path
import subprocess
import tempfile

from nr90_reference import extract


DRIVER = """program compare_seed_updates
    use nr, only: irbit1, irbit2
    implicit none
    integer :: a, b, i, first, second
    a = 12345
    b = 111
    do i=1,40
        if (irbit1(a) == 1) then
            first = 1
        else
            first = 0
        end if
        second = irbit2(b)
        print '(i3,1x,i1,1x,i12,1x,i1,1x,i12)', i, first, a, second, b
    end do
end program
"""


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("archive", type=Path)
    parser.add_argument("--candidate", required=True, type=Path)
    parser.add_argument("--gnu", required=True)
    parser.add_argument("--stock", action="store_true", help="also run the full, unchanged stock drivers")
    args = parser.parse_args()
    with tempfile.TemporaryDirectory(prefix="nr90-irbit-") as tmp:
        root = Path(tmp)
        extract(args.archive.resolve(), root)
        recipes, examples = root / "f90" / "recipes", root / "f90" / "examples"
        candidate, ref = args.candidate.resolve(), root / "reference.exe"

        def run(*argv):
            p = subprocess.run(argv, cwd=root, capture_output=True, timeout=600)
            assert p.returncode == 0 and not p.stderr, p
            return p.stdout.replace(b"\r\n", b"\n")

        def compare(deps, driver, rows, label, *options):
            sources = [recipes / (s + ".f90") for s in ("nrtype", "nr", *deps)] + [driver]
            run(args.gnu, "-O0", "-fcheck=all", "-ffpe-trap=invalid,zero,overflow", *sources, "-o", ref)
            want = run(ref)
            assert len(want.splitlines()) == rows
            run(candidate, "--check", *sources)
            got = run(candidate, *options, *sources)
            assert got == want, (label, got, want)
            print(f"PASS: {label} matches gfortran", flush=True)

        driver = root / "walk.f90"
        driver.write_text(DRIVER)
        compare(("irbit1", "irbit2"), driver, 40, "40 steps of both bit and seed streams")
        if args.stock:
            for i in (1, 2):
                compare((f"irbit{i}",), examples / f"xirbit{i}.f90", 17, f"unchanged XIRBIT{i}",
                        "--max-steps", "10000000")


if __name__ == "__main__":
    main()
