"""Compare the unchanged Numerical Recipes SORT through a standalone INOUT relay."""
import argparse
from pathlib import Path
import subprocess
import tempfile

from nr90_reference import extract


SOURCE = """module bridge
    implicit none
    interface
        subroutine outer(keys)
            real, dimension(:), intent(inout) :: keys
        end subroutine
    end interface
end module

program witness
    use bridge, only: outer
    implicit none
    real :: keys(17)
    keys = [7.,14.,4.,11.,1.,8.,15.,5.,12.,2.,9.,16.,6.,13.,3.,10.,0.]
    call outer(keys)
    print '(17f5.0)', keys
end program

subroutine outer(keys)
    use nr, only: sort
    implicit none
    real, dimension(:), intent(inout) :: keys
    call sort(keys)
end subroutine
"""


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("archive", type=Path)
    parser.add_argument("--gnu", required=True)
    parser.add_argument("--candidate", required=True, type=Path)
    args = parser.parse_args()
    with tempfile.TemporaryDirectory(prefix="nr90-sort-relay-") as work:
        root = Path(work)
        extract(args.archive.resolve(), root)
        recipes = root / "f90/recipes"
        src = root / "witness.f90"
        exe = root / "reference.exe"
        src.write_text(SOURCE, encoding="ascii")
        sources = [recipes / (name + ".f90") for name in ("nrtype", "nrutil", "nr", "sort")] + [src]

        def run(*cmd):
            return subprocess.run(cmd, cwd=root, capture_output=True, timeout=90)

        built = run(args.gnu, "-O0", "-fcheck=all", *sources, "-o", exe)
        assert built.returncode == 0, built
        ref = run(exe)
        assert ref.returncode == 0 and list(map(float, ref.stdout.split())) == list(range(17)), ref
        candidate = run(args.candidate.resolve(), *sources)
        assert candidate.returncode == 0 and candidate.stdout == ref.stdout, (candidate, ref)
        print("PASS unchanged SORT through a standalone INOUT snapshot relay (GNU and FortFront)")


if __name__ == "__main__":
    main()
