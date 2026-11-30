"""Check independent readonly knot/result extent associations."""
import argparse
from pathlib import Path
import subprocess
import tempfile
parser=argparse.ArgumentParser()
parser.add_argument("--candidate",required=True)
parser.add_argument("--gnu",required=True)
args=parser.parse_args()
s="""subroutine adaptive(m,n,x,y)
  implicit none
  integer :: m,n,i,j,k
  real(8) :: x(m),y(n),d
  do j=1,m-1
    d=abs(x(j+1)-x(j))
    k=int(d)+nint(d/2d0)
    do i=1,k
      if (i<=n) y(i)=x(j)+real(i,kind=8)*d/real(k,kind=8)
    end do
  end do
end subroutine
program verify
  implicit none
  real(8) :: x(4), y(5)
  x=[2d0,4d0,0d0,41d0]
  y=42d0
  call adaptive(3,4,x,y)
  call adaptive(3,0,x,y)
  write(*,'(5f8.3)') y
  write(*,'(4f8.3)') x
end program
"""
with tempfile.TemporaryDirectory() as td:
  def run(*argv):
    return subprocess.run(argv,cwd=td,capture_output=True,text=True,timeout=60)
  p=Path(td,"test.f90")
  p.write_text(s)
  g=run(args.gnu,"-std=f2018","-fcheck=all",p,"-o","gnu")
  assert g.returncode==0,g
  g,f=run("./gnu"),run(args.candidate,p)
  assert g.returncode==f.returncode==0 and g.stdout==f.stdout,(g,f)
  assert list(map(float,f.stdout.split()))==[4.667,5.333,6,6.667,42,2,4,0,41],f
  for old,new in (
    ("adaptive(3,4,x,y)","adaptive(3,4,x,x)"),
    ("adaptive(3,4,x,y)","adaptive(3,4,x,(y))"),
    ("    d=abs","    x(j)=0d0\n    d=abs"),
  ):
    p.write_text(s.replace(old,new,1))
    f=run(args.candidate,"--check",p)
    assert f.returncode!=0,(old,new,f)
