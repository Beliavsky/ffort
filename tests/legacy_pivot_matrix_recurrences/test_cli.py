"""Read immutable pivot/factor data while updating separate matrices and vectors."""
import argparse
from pathlib import Path
import subprocess
import tempfile

p=argparse.ArgumentParser()
p.add_argument("--candidate",required=True)
p.add_argument("--gnu",required=True)
args=p.parse_args()
source="""subroutine matrix_result(n,piv,lu,a)
  implicit none
  integer :: n,i,j
  integer :: piv(n)
  real(8) :: lu(n,n),a(n,n),work(n)
  a(1:n,1:n)=lu(1:n,1:n)
  do i=1,n
    j=piv(i)
    work(1:n)=lu(1:n,j)
    a(1:n,i)=a(1:n,i)+work(1:n)
  end do
end subroutine
subroutine vector_result(n,piv,lu,x,y)
  implicit none
  integer :: n,i,j
  integer :: piv(n)
  real(8) :: lu(n,n),x(n),y(n)
  y(1:n)=x(1:n)
  do j=1,n
    i=piv(j)
    y(1:n)=y(1:n)+lu(1:n,i)*x(j)
  end do
end subroutine
program main
  implicit none
  integer :: piv(3)
  real(8) :: lu(2,3),a(2,3),x(3),y(3)
  piv=[2,1,41]
  lu=reshape([2d0,3d0,5d0,7d0,42d0,42d0],[2,3])
  a=43d0
  x=[4d0,1d0,44d0]
  y=45d0
  call matrix_result(2,piv,lu,a)
  call vector_result(2,piv,lu,x,y)
  call matrix_result(0,piv,lu,a)
  call vector_result(0,piv,lu,x,y)
  write(*,'(2f8.2)') a,lu
  write(*,'(3f8.2)') x,y
  write(*,'(3i8)') piv
end program
"""
with tempfile.TemporaryDirectory() as tmp:
  def run(*a):
    return subprocess.run(a,cwd=tmp,text=True,capture_output=True,timeout=60)
  path=Path(tmp,"test.f90")
  path.write_text(source)
  g=run(args.gnu,"-std=f2018","-fcheck=all",path,"-o","gnu")
  assert g.returncode==0,g
  g,f=run("./gnu"),run(args.candidate,path)
  assert g.returncode==f.returncode==0 and g.stdout==f.stdout,(g,f)
  assert list(map(float,f.stdout.split()))==[7,10,7,10,43,43,2,3,5,7,42,42,4,1,44,26,32,45,2,1,41],f
  for old,new in (
      ("call matrix_result(2,piv,lu,a)","call matrix_result(2,piv,lu,lu)"),
      ("call vector_result(2,piv,lu,x,y)","call vector_result(2,piv,lu,x,x)"),
      ("work(1:n)=lu(1:n,j)","piv(i)=i\n    work(1:n)=lu(1:n,j)"),
      ("y(1:n)=x(1:n)","lu(1,1)=0d0\n  y(1:n)=x(1:n)"),
      ("y(1:n)=x(1:n)","x(1)=0d0\n  y(1:n)=x(1:n)"),
  ):
    path.write_text(source.replace(old,new))
    f=run(args.candidate,"--check",path)
    assert f.returncode!=0,(old,new,f)
  path.write_text(source.replace("piv=[2,1,41]", "piv=[3,1,41]"))
  f=run(args.candidate,path)
  assert f.returncode!=0 and not f.stdout and "bound" in f.stderr.lower(),f
