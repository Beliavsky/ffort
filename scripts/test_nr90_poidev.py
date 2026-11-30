"""Compare unchanged POIDEV output and RNG state for a short fixed-seed trace."""

import argparse
from pathlib import Path
import subprocess
import tempfile

from nr90_reference import extract

# Keep the function call and RANS observation in separate statements.
# A zero result is not proof that POIDEV was evaluated once.
PROBE = """
program witness
  use nrtype, only: sp
  use nr, only: poidev
  use ran_state, only: ran_seed, rans
  implicit none
  integer :: j,k,count,seeds(5)
  real(sp) :: mean, means(8)=[0.0_sp,0.0_sp,3.0_sp,3.0_sp,12.0_sp,12.0_sp,3.0_sp,0.0_sp]
  call ran_seed(sequence=17)
  do k=1,size(means)
    mean=means(k)
    j=int(poidev(mean))+1
    print '(2i15)',j,rans
  end do
  call ran_seed(size=count)
  if(count/=5)error stop 1
  call ran_seed(get=seeds)
  print '(5i15)',seeds
end program
"""

EXPECTED = [
    (1, 28022036),
    (1, 2016875526),
    (1, 48480353),
    (4, -851162305),
    (16, 1210156568),
    (16, -1552817519),
    (5, -1932537807),
    (1, -207556414),
    (2104903316, 1980135056, 436920205, -1243157188, 665902091),
]


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("archive", type=Path)
    p.add_argument("--gnu", required=True)
    p.add_argument("--candidate", type=Path)
    a = p.parse_args()
    with tempfile.TemporaryDirectory(prefix="nr90-poidev-") as temp:
        root = Path(temp)
        extract(a.archive.resolve(), root)
        recipes = root / "f90/recipes"
        names = ("nrtype", "nrutil", "nr", "gammln", "poidev", "ran_state", "ran1")
        src = root / "probe.f90"
        src.write_text(PROBE, encoding="ascii")
        originals = [recipes / (name + ".f90") for name in names]
        exe = root / "gnu.exe"

        def run(*args):
            return subprocess.run(args, cwd=root, capture_output=True, timeout=60)

        b = run(a.gnu, "-std=legacy", "-O0", "-fwrapv", "-fcheck=all", *originals, src, "-o", exe)
        assert b.returncode == 0, b
        gnu = run(exe)
        assert gnu.returncode == 0, gnu
        got = [tuple(map(int, line.split())) for line in gnu.stdout.splitlines()]
        assert got == EXPECTED, (got, EXPECTED)
        if a.candidate:
            cand = run(a.candidate.resolve(), "--wrap-int32", *originals, src)
            assert cand.returncode == 0 and cand.stdout == gnu.stdout, (gnu, cand)
        print("PASS unchanged POIDEV: seed-17 zero-mean effects, branch switches, and final state",
              "(GNU and FortFront)" if a.candidate else "(GNU reference only)")


if __name__ == "__main__":
    main()
