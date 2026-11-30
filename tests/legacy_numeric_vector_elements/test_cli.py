"""Check separate legacy vector outputs, scalar conversions, and node generation."""
import argparse
import subprocess
import tempfile
from pathlib import Path

parser=argparse.ArgumentParser()
parser.add_argument("--candidate", required=True)
parser.add_argument("--gnu", required=True)
args=parser.parse_args()
source="""subroutine rounded(n,x,y)
  implicit none
  integer :: n,i
  real(8) :: x(n),y(n),z
  do i=1,n
    z=real(int(x(i)),kind=8)
    if (z<x(i)) z=z+1d0
    y(i)=z
  end do
end subroutine
subroutine nodes(n,a,b,y)
  implicit none
  integer :: n,i
  real(8) :: a,b,y(n),c
  real(8), parameter :: pi=3.141592653589793d0
  if (n==1) then
    y(1)=(a+b)/2d0
  else
    do i=1,n
      c=cos(real(i-1,kind=8)*pi/real(n-1,kind=8))
      if (mod(n,2)==1) then
        if (2*i-1==n) c=0d0
      end if
      y(i)=((1d0+c)*a+(1d0-c)*b)/2d0
    end do
  end if
end subroutine
program main
  implicit none
  real(8) :: x(5),y(5),a,b
  a=2d0
  b=8d0
  x=[-2.9d0,-1d0,0d0,2.9d0,41d0]
  y=42d0
  call rounded(4,x,y)
  call rounded(0,x,y)
  write(*,'(5f9.2)') y
  call nodes(3,a,b,y)
  call nodes(0,a,b,y)
  write(*,'(5f9.2)') y
  call nodes(1,b,a,y)
  write(*,'(5f9.2)') y
  write(*,'(5f9.2)') x
  write(*,'(2f9.2)') a,b
end program
"""
with tempfile.TemporaryDirectory() as tmp:
    def run(*argv):
        return subprocess.run(argv,cwd=tmp,capture_output=True,text=True,timeout=60)
    path=Path(tmp,"nodes.f90")
    path.write_text(source)
    g=run(args.gnu,"-std=f2018","-fcheck=all",path,"-o","gnu")
    assert g.returncode==0,g
    g,f=run("./gnu"),run(args.candidate,path)
    assert g.returncode==f.returncode==0 and g.stdout==f.stdout,(g,f)
    assert list(map(float,f.stdout.split()))==[-2,-1,0,3,42,2,5,8,3,42,5,5,8,3,42,-2.9,-1,0,2.9,41,2,8], f
    for old,new in [
        ("call rounded(4,x,y)","call rounded(4,x,x)"),
        ("call nodes(3,a,b,y)","call nodes(3,a,b,y+1d0)"),
        ("    z=real","    x(i)=0d0\n    z=real"),
        ("  if (n==1)","  a=0d0\n  if (n==1)"),
    ]:
        path.write_text(source.replace(old,new,1))
        f=run(args.candidate,"--check",path)
        assert f.returncode!=0,(old,new,f)
