"""Exercise checked scalar hints and batched integer interval outputs."""
import argparse
import subprocess
import tempfile
from pathlib import Path

parser=argparse.ArgumentParser()
parser.add_argument("--candidate", required=True)
parser.add_argument("--gnu", required=True)
args=parser.parse_args()
source="""subroutine bound_one(n,x,q,hint)
  implicit none
  integer :: n,hint
  real(8) :: x(n),q
  if (n<2) then
    write(*,'(a)') 'need two knots'
    stop 1
  end if
  if (hint<1 .or. hint>=n) hint=1
  do
    if (hint>=n-1) return
    if (q<x(hint+1)) return
    hint=hint+1
  end do
end subroutine
subroutine bound_many(n,x,m,q,limits)
  implicit none
  integer :: n,m,i,j
  integer :: limits(m)
  real(8) :: x(n),q(m)
  do i=1,m
    limits(i)=-1
    if (q(i)<x(1) .or. q(i)>x(n)) cycle
    j=1
    do while (j<n-1)
      if (q(i)<x(j+1)) exit
      j=j+1
    end do
    limits(i)=j
  end do
end subroutine
program main
  implicit none
  integer :: hint,bounds(6)
  real(8) :: x(6),q(5)
  x=[0d0,10d0,20d0,30d0,40d0,86d0]
  q=[-5d0,10d0,35d0,45d0,87d0]
  hint=0
  bounds=88
  call bound_one(5,x,35d0,hint)
  call bound_many(5,x,4,q,bounds)
  call bound_many(5,x,0,q,bounds)
  write(*,'(7i8)') hint,bounds
  write(*,'(6f9.2)') x
  write(*,'(5f9.2)') q
end program
"""
with tempfile.TemporaryDirectory() as tmp:
    def run(*argv):
        return subprocess.run(argv,cwd=tmp,capture_output=True,text=True,timeout=60)
    path=Path(tmp,"search.f90")
    for status,old,new in [
        (0,"",""),
        (1,"call bound_one(5","call bound_one(1"),
    ]:
        path.write_text(source.replace(old,new) if old else source)
        g=run(args.gnu,"-std=f2018","-fcheck=all",path,"-o","gnu")
        assert g.returncode==0,g
        g,f=run("./gnu"),run(args.candidate,path)
        assert g.returncode==f.returncode==status and g.stdout==f.stdout,(g,f)
        if status==0:
            assert list(map(float,f.stdout.split()))==[4,-1,2,4,-1,88,88,0,10,20,30,40,86,-5,10,35,45,87],f
    for old,new in [
        ("call bound_many(5,x,4,q,bounds)","call bound_many(5,x,4,q,bounds+1)"),
        ("call bound_one(5,x,35d0,hint)","call bound_one(5,x,35d0,(hint))"),
        ("    limits(i)=-1","    q(i)=0d0\n    limits(i)=-1"),
        ("    limits(i)=-1","    x(1)=0d0\n    limits(i)=-1"),
    ]:
        path.write_text(source.replace(old,new,1))
        f=run(args.candidate,"--check",path)
        assert f.returncode!=0,(old,new,f)
