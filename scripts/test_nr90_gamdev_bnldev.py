"""Replay the original GAMDEV and BNLDEV scalar and vector RNG paths."""
import argparse
from pathlib import Path
import subprocess
import tempfile

from nr90_reference import extract

GAMDEV = """
program witness
  use nr, only: gamdev
  use ran_state, only: ran_seed, rans
  implicit none
  integer :: shape,k,n,seeds(30),shapes(6)=[3,7,5,1,8,2]
  real :: y
  call ran_seed(sequence=31)
  do k=1,size(shapes)
    shape=shapes(k)
    y=gamdev(shape)
    print '(f18.7,i15)', y,rans
  end do
  call ran_seed(size=n)
  if(n/=size(seeds))error stop 1
  call ran_seed(get=seeds)
  print '(5i15)',seeds
end program
"""

BNLDEV = """
program witness
  use nr, only: bnldev
  use ran_state, only: ran_seed, rans
  implicit none
  integer, parameter :: small=5, many=30
  integer :: j,k,n,seeds(30)
  real :: p
  call ran_seed(sequence=43)
  p=0.4
  j=int(bnldev(p,small))
  print '(2i15)',j,rans
  p=0.01
  j=int(bnldev(p,many))
  print '(2i15)',j,rans
  p=0.4
  do k=1,3
    j=int(bnldev(p,many))
    print '(2i15)',j,rans
  end do
  p=0.7
  j=int(bnldev(p,small))
  print '(2i15)',j,rans
  call ran_seed(size=n)
  if(n/=size(seeds))error stop 1
  call ran_seed(get=seeds)
  print '(5i15)',seeds
end program
"""


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("archive", type=Path)
    parser.add_argument("--gnu", required=True)
    parser.add_argument("--candidate", type=Path)
    parser.add_argument("--only", choices=("gamdev", "bnldev"))
    args = parser.parse_args()
    with tempfile.TemporaryDirectory(prefix="nr90-rng-consumers-") as temp:
        folder = Path(temp)
        extract(args.archive.resolve(), folder)
        recipes = folder / "f90/recipes"

        def run(*command):
            return subprocess.run(command, cwd=folder, capture_output=True, timeout=90)

        for name, script in (("gamdev", GAMDEV), ("bnldev", BNLDEV)):
            if args.only and args.only != name:
                continue
            names = ["nrtype", "nrutil", "nr", name]
            if name == "bnldev":
                names.append("gammln")
            names.extend(["ran_state", "ran1"])
            sources = [recipes / f"{entry}.f90" for entry in names]
            src = folder / "witness.f90"
            src.write_text(script, encoding="ascii")
            exe = folder / "reference.exe"
            build = run(args.gnu, "-std=legacy", "-O0", "-fwrapv", "-fcheck=all", *sources, src, "-o", exe)
            assert build.returncode == 0, build
            ref = run(exe)
            assert ref.returncode == 0 and len(ref.stdout.splitlines()) == 12, ref
            if args.candidate:
                result = run(args.candidate.resolve(), "--wrap-int32", *sources, src)
                assert result.returncode == 0 and result.stdout == ref.stdout, (result, ref)
            print(f"PASS {name.upper()} original: scalar/vector draws and 30-word state",
                  "(GNU and FortFront)" if args.candidate else "(GNU reference only)")


if __name__ == "__main__":
    main()
