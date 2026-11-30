"""Bounds and ownership checks for active vector fills and converted outputs."""
import argparse
from pathlib import Path
import subprocess
import tempfile
p=argparse.ArgumentParser()
p.add_argument("--candidate",required=True)
p.add_argument("--gnu",required=True)
args=p.parse_args()
s="""subroutine broadcast(n,c,x)
  implicit none
  integer :: n
  real(8) :: c,x(n)
  x(1:n)=c
end subroutine
subroutine first_match(n,x,tol,labels)
  implicit none
  integer :: n,i,j
  integer :: labels(n)
  real(8) :: x(n),tol
  labels(1:n)=-1
  do i=1,n
    if (labels(i)==-1) then
      do j=i,n
        if (abs(x(i)-x(j))<=tol) labels(j)=i
      end do
    end if
  end do
end subroutine
subroutine truncation(n,x,labels)
  implicit none
  integer :: n,i
  integer :: labels(n)
  real(8) :: x(n)
  do i=1,n
    labels(i)=int(x(i))
  end do
end subroutine
program main
  implicit none
  real(8) :: x(6),backup(6)
  integer :: labels(6),rounded(6)
  x=[2d0,-2.25d0,2.125d0,-2.3d0,5d0,41d0]
  backup=42d0
  labels=43
  rounded=44
  call broadcast(5,7d0,backup)
  call broadcast(0,1d0,backup)
  call first_match(5,x,.2d0,labels)
  call first_match(0,x,.2d0,labels)
  call truncation(5,x,rounded)
  call truncation(0,x,rounded)
  write(*,'(6f9.3)') backup,x
  write(*,'(6i6)') labels,rounded
end program
"""
with tempfile.TemporaryDirectory() as td:
  def run(*argv):
    return subprocess.run(argv,cwd=td,capture_output=True,text=True,timeout=60)
  path=Path(td,"test.f90")
  path.write_text(s)
  g=run(args.gnu,"-std=f2018","-fcheck=all",path,"-o","gnu")
  assert g.returncode==0,g
  g,f=run("./gnu"),run(args.candidate,path)
  assert g.returncode==f.returncode==0 and g.stdout==f.stdout,(g,f)
  assert list(map(float,f.stdout.split()))==[7,7,7,7,7,42,2,-2.25,2.125,-2.3,5,41,1,2,1,2,5,43,2,-2,2,-2,5,44],f
  for a,b in [
      ("broadcast(5,7d0,backup)","broadcast(5,7d0,(backup))"),
      ("  x(1:n)=c","  c=1d0\n  x(1:n)=c"),
      ("  labels(1:n)=-1","  x(1)=1d0\n  labels(1:n)=-1"),
      ("truncation(5,x,rounded)","truncation(5,x,rounded+1)"),
  ]:
    path.write_text(s.replace(a,b,1))
    f=run(args.candidate,"--check",path)
    assert f.returncode!=0,(a,b,f)
