"""Test an ordinary single-RHS matrix kernel with private factor workspace."""
import argparse
from pathlib import Path
import subprocess
import tempfile

p = argparse.ArgumentParser()
p.add_argument("--candidate", required=True)
p.add_argument("--gnu", required=True)
args = p.parse_args()
source = """subroutine solve(n,a,b,info)
  implicit none
  integer :: n,info,i,j
  real(8) :: a(n,n),b(n),c(n,n),row(n),t
  info=0
  c(1:n,1:n)=a(1:n,1:n)
  if (n==0) return
  if (abs(c(1,1))<abs(c(n,1))) then
    row(1:n)=c(1,1:n)
    c(1,1:n)=c(n,1:n)
    c(n,1:n)=row(1:n)
    t=b(1)
    b(1)=b(n)
    b(n)=t
  end if
  do i=1,n
    if(c(i,i)==0d0) then
      info=i
      write(*,'(a,i8)') 'zero pivot ',info
      stop 1
    end if
    do j=i+1,n
      t=c(j,i)/c(i,i)
      c(j,i+1:n)=c(j,i+1:n)-t*c(i,i+1:n)
      b(j)=b(j)-t*b(i)
    end do
  end do
  do i=n,1,-1
    b(i)=b(i)/c(i,i)
    b(1:i-1)=b(1:i-1)-c(1:i-1,i)*b(i)
  end do
end subroutine
program main
  implicit none
  real(8) :: a(2,2),b(3)
  integer :: info
  a=reshape([0d0,2d0,1d0,3d0],[2,2])
  b=[5d0,23d0,-99d0]
  call solve(2,a,b,info)
  write(*,'(i3,3g14.6)') info,b
  call solve(0,a,b,info)
  write(*,'(i3,3g14.6)') info,b
  write(*,'(2g14.6)') a
end program
"""
with tempfile.TemporaryDirectory() as tmp:
    def run(*cmd):
        return subprocess.run(cmd,cwd=tmp,text=True,capture_output=True,timeout=60)
    path=Path(tmp,"solve.f90")
    for program,status in [(source,0),(source.replace("0d0,2d0,1d0,3d0","0d0,2d0,0d0,3d0"),1)]:
        path.write_text(program)
        build=run(args.gnu,"-std=f2018","-fcheck=all",path,"-o","reference")
        assert build.returncode == 0, build
        ref,ff=run("./reference"),run(args.candidate,path)
        assert ref.returncode == ff.returncode == status and ref.stdout == ff.stdout, (ref,ff)
        if status:
            assert ff.stdout.strip().endswith("2") and "STOP 1" in ff.stderr, ff
        else:
            assert list(map(float,ff.stdout.split())) == [0,4,5,-99,0,4,5,-99,0,2,1,3], ff
    for old,new in [
        ("  info=0","  n=1\n  info=0"), ("  info=0","  a(1,1)=1d0\n  info=0"),
        ("  info=0","  call unknown()\n  info=0"),
        ("'zero pivot ',info","'zero pivot ',j"),
        ("call solve(2,a,b,info)","call solve(2,a,(b),info)"),
        ("call solve(2,a,b,info)","call solve(2,a,b,(info))"),
    ]:
        path.write_text(source.replace(old,new,1))
        ff=run(args.candidate,"--check",path)
        assert ff.returncode != 0 and not ff.stdout, (old,new,ff)
