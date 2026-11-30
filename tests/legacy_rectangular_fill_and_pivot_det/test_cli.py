"""Verify full active zero fills and independent LU determinant outputs."""
import argparse
from pathlib import Path
import subprocess
import tempfile

p=argparse.ArgumentParser()
p.add_argument("--candidate",required=True)
p.add_argument("--gnu",required=True)
args=p.parse_args()
s="""subroutine clear_rectangle(m,n,a)
  implicit none
  integer :: m,n
  real(8) :: a(m,n)
  a(1:m,1:n)=0d0
end subroutine
subroutine determinant(n,pivot,lu,d)
  implicit none
  integer :: n,i
  integer :: pivot(n)
  real(8) :: lu(n,n),d
  d=1d0
  do i=1,n
    d=d*lu(i,i)
    if (pivot(i)/=i) d=-d
  end do
end subroutine
program main
  implicit none
  real(8) :: r(2,4),lu(2,3),d
  integer :: piv(3)
  r=41d0
  call clear_rectangle(2,3,r)
  call clear_rectangle(2,0,r)
  call clear_rectangle(0,3,r)
  write(*,'(2f8.2)') r
  piv=[2,2,42]
  lu=reshape([2d0,3d0,5d0,7d0,43d0,43d0],[2,3])
  call determinant(2,piv,lu,d)
  write(*,'(f8.2,3i8)') d,piv
  call determinant(0,piv,lu,d)
  write(*,'(f8.2)') d
  write(*,'(2f8.2)') lu
end program
"""
with tempfile.TemporaryDirectory() as tmp:
  def run(*argv):
    return subprocess.run(argv,cwd=tmp,capture_output=True,text=True,timeout=60)
  path=Path(tmp,"input.f90")
  path.write_text(s)
  g=run(args.gnu,"-std=f2018","-fcheck=all",path,"-o","gnu")
  assert g.returncode==0,g
  g,f=run("./gnu"),run(args.candidate,path)
  assert g.returncode==f.returncode==0 and g.stdout==f.stdout,(g,f)
  assert list(map(float,f.stdout.split()))==[0]*6+[41,41,-14,2,2,42,1,2,3,5,7,43,43],f
  for before,after in (
      ("call clear_rectangle(2,3,r)","call clear_rectangle(2,3,r+1d0)"),
      ("a(1:m,1:n)=0d0","a(1:m,1:n)=0d0\n  m=1"),
      ("d=d*lu(i,i)","pivot(i)=i\n    d=d*lu(i,i)"),
      ("d=d*lu(i,i)","lu(i,i)=0d0\n    d=d*lu(i,i)"),
      ("call determinant(2,piv,lu,d)","call determinant(2,piv,lu,lu(1,1))"),
  ):
    path.write_text(s.replace(before,after,1))
    f=run(args.candidate,"--check",path)
    assert f.returncode!=0,(before,after,f)
