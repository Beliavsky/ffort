"""Check a square in-place recurrence on a separate factor and integer pivots."""
import argparse
from pathlib import Path
import subprocess
import tempfile

parser=argparse.ArgumentParser()
parser.add_argument("--candidate",required=True)
parser.add_argument("--gnu",required=True)
args=parser.parse_args()
source="""subroutine factor_square(n,a,pivot,lu,info)
  implicit none
  integer :: n, info, i, j
  integer :: pivot(n)
  real(8) :: a(n,n), lu(n,n)
  lu(1:n,1:n)=a(1:n,1:n)
  info=0
  do j=1,n
    pivot(j)=j
    if (abs(lu(j,j))==0d0) then
      info=j
      write(*,'(a,i8)') 'Zero pivot at ',info
      return
    end if
    do i=j+1,n
      lu(i,i:n)=lu(i,i:n)-lu(i,j)*lu(j,i:n)
    end do
  end do
end subroutine
program main
  implicit none
  real(8) :: a(2,3),lu(2,3)
  integer :: pivot(3),info
  a=reshape([2d0,1d0,3d0,4d0,41d0,41d0],[2,3])
  lu=42d0
  pivot=43
  call factor_square(2,a,pivot,lu,info)
  write(*,'(4i8)') info,pivot
  write(*,'(2f12.5)') lu,a
  a(1,1)=0d0
  pivot=43
  call factor_square(2,a,pivot,lu,info)
  write(*,'(4i8)') info,pivot
  call factor_square(0,a,pivot,lu,info)
  write(*,'(4i8)') info,pivot
end program
"""
with tempfile.TemporaryDirectory() as tmp:
    def run(*cmd):
        return subprocess.run(cmd,cwd=tmp,text=True,capture_output=True,timeout=60)
    path=Path(tmp,"factor_square.f90")
    path.write_text(source)
    g=run(args.gnu,"-std=f2018","-fcheck=all",path,"-o","reference")
    assert g.returncode==0,g
    g,f=run("./reference"),run(args.candidate,path)
    assert g.returncode==f.returncode==0 and g.stdout==f.stdout,(g,f)
    out=f.stdout.splitlines()
    assert [int(i) for i in out[0].split()]==[0,1,2,43],out
    assert [int(i) for i in out[-2].split()]==[1,1,43,43],out
    assert [int(i) for i in out[-1].split()]==[0,1,43,43],out
    for old,new in [
        ("call factor_square(2,a,pivot,lu,info)","call factor_square(2,a,pivot,a,info)"),
        ("call factor_square(2,a,pivot,lu,info)","call factor_square(2,a,pivot+1,lu,info)"),
        ("call factor_square(2,a,pivot,lu,info)","call factor_square(2,a,pivot,lu,pivot(1))"),
        ("  lu(1:n,1:n)=a(1:n,1:n)","  a(1,1)=0d0\n  lu(1:n,1:n)=a(1:n,1:n)"),
        ("  info=0","  n=1\n  info=0"),
    ]:
        path.write_text(source.replace(old,new,1))
        f=run(args.candidate,"--check",path)
        assert f.returncode!=0 and not f.stdout,(old,new,f)
