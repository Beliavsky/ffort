"""Check proof for two readonly vectors and a distinct scalar result."""
import argparse
import subprocess
import tempfile
from pathlib import Path

parser=argparse.ArgumentParser()
parser.add_argument("--candidate", required=True)
parser.add_argument("--gnu", required=True)
args=parser.parse_args()
source="""subroutine order_of(n,x,y,cmp)
  implicit none
  integer :: n,cmp,j
  real(8) :: x(n),y(n)
  cmp=0
  j=1
  do while (j<=n)
    if (x(j)<y(j)) then
      cmp=-1
      return
    else if (y(j)<x(j)) then
      cmp=1
      return
    end if
    j=j+1
  end do
end subroutine
program verify
  implicit none
  integer :: cmp
  real(8) :: x(5),y(5)
  x=[1d0,2d0,3d0,40d0,41d0]
  y=[1d0,3d0,2d0,42d0,43d0]
  call order_of(3,x,y,cmp)
  print '(i6)', cmp
  call order_of(3,y,x,cmp)
  print '(i6)', cmp
  call order_of(3,x,x,cmp)
  print '(i6)', cmp
  call order_of(0,x,y,cmp)
  print '(i6)', cmp
  print '(5f8.2)', x,y
end program
"""
with tempfile.TemporaryDirectory() as tmp:
    def run(*argv):
        return subprocess.run(argv,cwd=tmp,capture_output=True,text=True,timeout=60)
    path=Path(tmp,"compare.f90")
    path.write_text(source)
    g=run(args.gnu,"-std=f2018","-fcheck=all",path,"-o","gnu")
    assert g.returncode==0,g
    g,f=run("./gnu"),run(args.candidate,path)
    assert g.returncode==f.returncode==0 and g.stdout==f.stdout,(g,f)
    assert [float(i) for i in f.stdout.split()]==[-1,1,0,0,1,2,3,40,41,1,3,2,42,43],f
    for old,new in [
        ("call order_of(3,x,y,cmp)","call order_of(3,x,y,(cmp))"),
        ("call order_of(3,x,y,cmp)","call order_of(cmp,x,y,cmp)"),
        ("  cmp=0","  x(1)=0d0\n  cmp=0"),
        ("  cmp=0","  y(1)=0d0\n  cmp=0"),
    ]:
        path.write_text(source.replace(old,new,1))
        f=run(args.candidate,"--check",path)
        assert f.returncode!=0,(old,new,f)
