"""Check state copyback and row-specific bounds in legacy matrix fills."""
import argparse
from pathlib import Path
import subprocess
import tempfile

p = argparse.ArgumentParser()
p.add_argument("--candidate", required=True)
p.add_argument("--gnu", required=True)
args = p.parse_args()
source = """subroutine scaled(m,n,lo,hi,seed,a)
  implicit none
  integer :: m,n
  integer :: seed,i,j
  integer, parameter :: increment=1
  real(8) :: lo,hi,a(m,n)
  do j=1,n
    do i=1,m
      seed=seed+increment
      a(i,j)=lo+(hi-lo)*real(seed,kind=8)/10d0
    end do
  end do
end subroutine
subroutine by_row(m,n,lo,hi,seed,a)
  implicit none
  integer :: m,n
  integer :: seed,i,j
  real(8) :: lo(m),hi(m),a(m,n)
  if (seed==0) then
    write(*,'(a)') 'zero seed'
    stop 1
  end if
  do j=1,n
    do i=1,m
      seed=seed+1
      a(i,j)=lo(i)+(hi(i)-lo(i))*real(seed,kind=8)/10d0
    end do
  end do
end subroutine
program test
  implicit none
  integer :: seed
  real(8) :: a(2,3),lo(3),hi(3)
  seed=1
  a=99d0
  lo=[7d0,-2d0,91d0]
  hi=[7d0,2d0,92d0]
  call scaled(2,1,7d0,7d0,seed,a)
  write(*,'(i4,6f7.2)') seed,a
  call by_row(2,2,lo,hi,seed,a)
  write(*,'(i4,6f7.2)') seed,a
  call by_row(0,2,lo,hi,seed,a)
  write(*,'(i4,6f7.2)') seed,a
  write(*,'(6f7.2)') lo,hi
end program
"""
with tempfile.TemporaryDirectory() as tmp:
    def run(*argv):
        return subprocess.run(argv,cwd=tmp,text=True,capture_output=True,timeout=60)
    path=Path(tmp,"test.f90")
    for case, needle, replacement in (
        ("normal","",""),
        ("zero seed before empty loop","call by_row(0,2,lo,hi,seed,a)","seed=0\n  call by_row(0,2,lo,hi,seed,a)"),
    ):
        path.write_text(source if not needle else source.replace(needle,replacement,1))
        build=run(args.gnu,"-std=f2018","-fcheck=all",path,"-o","gnu")
        assert build.returncode==0,build
        g,f=run("./gnu"),run(args.candidate,path)
        assert g.returncode==f.returncode and g.stdout==f.stdout,(case,g,f)
        if case=="normal":
            rows=[list(map(float,s.split())) for s in f.stdout.splitlines()]
            assert rows==[[3,7,7,99,99,99,99],[7,7,0,7,.8,99,99],
                          [7,7,0,7,.8,99,99],[7,-2,91,7,2,92]],rows
    for old,new in (
        ("7d0,7d0,seed,a)","7d0,7d0,(seed),a)"),
        ("seed,a)\n  write","seed,a+1d0)\n  write"),
        ("seed=seed+1","lo(i)=1d0\n      seed=seed+1"),
        ("call by_row(2,2,lo,hi,seed,a)","call by_row(2,2,lo,hi,seed,lo)"),
    ):
        path.write_text(source.replace(old,new,1))
        f=run(args.candidate,"--check",path)
        assert f.returncode!=0,(old,new,f)
