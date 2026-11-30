"""Check scalar outputs and private array prefixes for external tuple searches."""
import argparse
from pathlib import Path
import subprocess
import tempfile

p = argparse.ArgumentParser()
p.add_argument("--candidate", required=True)
p.add_argument("--gnu", required=True)
a = p.parse_args()


def fixture(k):
    coords = ["x", "y", "z"][:k]
    values = ["vx", "vy", "vz"][:k]
    args0 = ",".join(coords + ["idx"])
    param = ",".join(values)
    arrays = ",".join(f"{x}(cap)" for x in coords)
    vectors = ",".join(f"{x}(n)" for x in coords)
    act_hi = ",".join(["3d0", "0d0"] + ["1d0"] * (k-2))
    act_lo = ",".join(["1d0", "2d0"] + ["2d0"] * (k-2))
    act_mid = ",".join(["2d0", "1d0"] + ["3d0"] * (k-2))
    defs = "\n".join(f"  {x}(n+1) = {v}" for x, v in zip(coords, values))
    get_row = "\n".join(f"    cur_{x} = {x}(idx(pos))" for x in coords)
    got = ",".join(f"cur_{x}" for x in coords)
    cmp = "\n".join(f"""  if (a{i} < b{i}) then
    cmp = -1
    return
  else if (a{i} > b{i}) then
    cmp = 1
    return
  end if""" for i in range(1, k+1))
    left = ",".join(f"a{i}" for i in range(1, k+1))
    right = ",".join(f"b{i}" for i in range(1, k+1))
    return f"""program p
  implicit none
  real(8) :: {arrays.replace('cap','4')}
  integer :: idx(4),n,i,err,before,hit,after
  n = 0
  idx = -7
  call insert(4,n,{args0},{act_hi},i,err)
  if(any([n,i,err]/=[1,1,0])) stop 1
  call insert(4,n,{args0},{act_lo},i,err)
  if(any([n,i,err]/=[2,2,0]).or.any(idx(1:2)/=[2,1])) stop 2
  call insert(4,n,{args0},{act_mid},i,err)
  if(any([n,i,err]/=[3,3,0]).or.any(idx(1:3)/=[2,3,1])) stop 3
  call insert(4,n,{args0},{act_mid},i,err)
  if(any([n,i,err]/=[3,3,0]).or.any(idx(1:3)/=[2,3,1])) stop 4
  call locate(3,{args0},{act_lo},before,hit,after)
  if (any([before,hit,after]/=[0,1,2]).or.idx(4)/=-7) stop 5
  print *, n,i,err,idx,before,hit,after
end program

subroutine insert(cap,n,{args0},{param},i,err)
  implicit none
  integer :: cap
  integer :: n
  integer :: idx(cap)
  integer :: i,err,before,hit,after
  real(8) :: {arrays},{param}
  call locate(n,{args0},{param},before,hit,after)
  err = 0
  if(hit /= 0) then
    i = idx(hit)
    return
  end if
  if(n >= cap) then
    err = 1
    return
  end if
{defs}
  idx(n+1:after+1:-1) = idx(n:after:-1)
  idx(after) = n + 1
  n = n + 1
  i = n
end

subroutine locate(n,{args0},{param},before,hit,after)
  implicit none
  integer :: n
  integer :: idx(n)
  integer :: before,hit,after,pos,cmp,order
  real(8) :: {vectors},{param},{got}
  before = 0
  hit = 0
  after = 1
  pos = 1
  do
    if(pos > n) return
{get_row}
    order = cmp({param},{got})
    if(order < 0) return
    if(order == 0) then
      hit = pos
      after = pos + 1
      return
    end if
    before = pos
    after = pos + 1
    pos = pos + 1
  end do
end

function cmp({left},{right})
  implicit none
  integer :: cmp
  real(8) :: {left},{right}
{cmp}
  cmp = 0
end
"""


def run(*argv):
    return subprocess.run(argv, text=True, capture_output=True, timeout=45)


with tempfile.TemporaryDirectory() as d:
    path, exe = Path(d) / "tuple.f90", Path(d) / "reference"
    for k in (2, 3):
        path.write_text(fixture(k))
        result = run(a.gnu, "-std=f2018", "-fcheck=all", str(path), "-o", str(exe))
        assert result.returncode == 0, result
        gnu, ffort = run(str(exe)), run(a.candidate, str(path))
        assert gnu.returncode == ffort.returncode == 0, (gnu, ffort)
        assert list(map(int, gnu.stdout.split())) == list(map(int, ffort.stdout.split()))
    original = fixture(3)
    for src in (
        original.replace("before,hit,after)\n  err", "before,hit,hit)\n  err", 1),
        original.replace("before,hit,after)\n  err", "before,(hit),after)\n  err", 1),
        original.replace("  before = 0\n", "  x(1) = 42d0\n  before = 0\n", 1),
        original.replace("  n = 0\n", "  n = 5\n", 1),
    ):
        path.write_text(src)
        rejected = run(a.candidate, str(path))
        assert rejected.returncode != 0 and not rejected.stdout.strip(), rejected
