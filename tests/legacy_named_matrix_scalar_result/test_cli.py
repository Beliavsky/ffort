"""A named/dynamic matrix input can compute one writable integer result."""
import argparse
from pathlib import Path
import subprocess
import tempfile

parser = argparse.ArgumentParser()
parser.add_argument("--candidate", required=True)
parser.add_argument("--gnu", required=True)
args = parser.parse_args()
source = """subroutine orient(n,a,direction)
  implicit none
  integer :: n
  integer,parameter :: k=3
  real(8) :: a(k,n)
  integer :: direction,i
  direction=0
  i=1
  do
    i=i+1
    if (i>n) return
    if (a(k,i)>a(k,i-1)) then
      direction=1
      exit
    else if (a(k,i)<a(k,i-1)) then
      direction=-1
      exit
    end if
  end do
end subroutine
program main
  implicit none
  real(8) :: a(3,3)
  integer :: n,direction
  n=3
  a=0d0
  call orient(n,a,direction)
  print *,direction
  a(3,:)=[4d0,4d0,5d0]
  call orient(n,a,direction)
  print *,direction
  a(3,:)=[4d0,4d0,3d0]
  call orient(n,a,direction)
  print *,direction,n,a(3,:)
end program
"""
with tempfile.TemporaryDirectory() as tmp:
    def run(*cmd):
        return subprocess.run(cmd, cwd=tmp, text=True, capture_output=True, timeout=45)

    fixture = Path(tmp, "direction.f90")
    fixture.write_text(source)
    build = run(args.gnu, "-std=f2018", "-fcheck=all", fixture, "-o", "reference")
    assert build.returncode == 0, build
    for cmd in [("./reference",), (args.candidate, fixture)]:
        ff = run(*cmd)
        assert ff.returncode == 0 and list(map(float, ff.stdout.split())) == [0,1,-1,3,4,4,3], ff
    for old,new in [
        ("  direction=0", "  a(1,1)=99d0\n  direction=0"),
        ("  direction=0", "  n=1\n  direction=0"),
        ("call orient(n,a,direction)", "call orient(n,a,n)"),
        ("call orient(n,a,direction)", "call orient(n,a,(direction))"),
    ]:
        fixture.write_text(source.replace(old,new))
        ff = run(args.candidate, "--check", fixture)
        assert ff.returncode != 0 and not ff.stdout, ff
