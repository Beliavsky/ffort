"""Compare checked forward and reversed vector slices with gfortran."""
import argparse
import subprocess
import tempfile
from pathlib import Path

parser=argparse.ArgumentParser()
parser.add_argument("--candidate", required=True)
parser.add_argument("--gnu", required=True)
args=parser.parse_args()
source="""subroutine wrap_product(n,x,y,z)
  implicit none
  integer :: n,j
  real(8) :: x(n),y(n),z(n)
  do j=1,n
    z(j)=dot_product(x(1:j),y(j:1:-1))+dot_product(x(j+1:n),y(n:j+1:-1))
  end do
end subroutine
subroutine copy_prefix(n,x,y)
  implicit none
  integer :: n
  real(8) :: x(n),y(n)
  y(1:n)=x(1:n)
end subroutine
program verify
  implicit none
  real(8) :: x(5),y(5),z(5),r(5)
  x=[1d0,2d0,3d0,4d0,41d0]
  y=[1d0,2d0,4d0,8d0,42d0]
  z=43d0
  r=44d0
  call wrap_product(4,x,y,z)
  call wrap_product(0,x,y,z)
  call copy_prefix(3,z,r)
  call copy_prefix(0,z,r)
  print '(5f8.2)', z,r,x,y
end program
"""
with tempfile.TemporaryDirectory() as tmp:
    def run(*argv):
        return subprocess.run(argv,cwd=tmp,capture_output=True,text=True,timeout=60)
    path=Path(tmp,"dot.f90")
    path.write_text(source)
    g=run(args.gnu,"-std=f2018","-fcheck=all",path,"-o","gnu")
    assert g.returncode==0,g
    g,f=run("./gnu"),run(args.candidate,path)
    assert g.returncode==f.returncode==0 and g.stdout==f.stdout,(g,f)
    assert [float(i) for i in f.stdout.split()]==[37,44,43,26,43,37,44,43,44,44,1,2,3,4,41,1,2,4,8,42],f
    for old,new in [
        ("call wrap_product(4,x,y,z)","call wrap_product(4,x,y,x)"),
        ("call wrap_product(4,x,y,z)","call wrap_product(4,x,y,y)"),
        ("    z(j)=","    y(j)=1d0\n    z(j)="),
        ("call copy_prefix(3,z,r)","call copy_prefix(3,z,(r))"),
        ("call copy_prefix(3,z,r)","call copy_prefix(3,z,z)"),
    ]:
        path.write_text(source.replace(old,new,1))
        f=run(args.candidate,"--check",path)
        assert f.returncode!=0,(old,new,f)
