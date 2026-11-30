"""Check matrix-only copy and closed kernels with inferred read/write effects."""
import argparse
from pathlib import Path
import subprocess
import tempfile

p = argparse.ArgumentParser()
p.add_argument("--candidate", required=True)
p.add_argument("--gnu", required=True)
args = p.parse_args()
source = """subroutine copy(m,n,a,c)
  implicit none
  integer :: m,n
  real(8) :: a(m,n),c(m,n)
  c(1:m,1:n)=a(1:m,1:n)
end subroutine
subroutine factor(n,a,c,info)
  implicit none
  integer :: n,info,i,j
  real(8) :: a(n,n),c(n,n),v
  c(1:n,1:n)=a(1:n,1:n)
  info=0
  do j=1,n
    c(j,1:j-1)=0d0
    do i=j,n
      v=c(i,j)-dot_product(c(1:j-1,j),c(1:j-1,i))
      if (i==j) then
        if (v<=0d0) then
          info=1
          return
        end if
        c(j,i)=sqrt(v)
      else
        c(j,i)=v/c(j,j)
      end if
    end do
  end do
end subroutine
subroutine cross(m,n,x,c)
  implicit none
  integer :: m,n,i,j,k
  real(8) :: x(m,n),c(m,m),avg(m)
  c(1:m,1:m)=0d0
  if (n<=1) return
  do i=1,m
    avg(i)=sum(x(i,1:n))/real(n,kind=8)
  end do
  do j=1,m
    do i=1,m
      do k=1,n
        c(i,j)=c(i,j)+(x(i,k)-avg(i))*(x(j,k)-avg(j))
      end do
    end do
  end do
  c(1:m,1:m)=c(1:m,1:m)/real(n-1,kind=8)
end subroutine
program main
  implicit none
  real(8) :: a(2,2), c(2,3),x(2,3)
  integer :: flag
  a=reshape([4d0,2d0,2d0,5d0],[2,2])
  c=-99d0
  call copy(2,2,a,c)
  call copy(2,0,a,c)
  write(*,'(2g14.6)') c
  call factor(2,a,c,flag)
  write(*,'(i3)') flag
  write(*,'(2g14.6)') c
  a(1,1)=-1d0
  call factor(2,a,c,flag)
  write(*,'(i3)') flag
  call factor(0,a,c,flag)
  write(*,'(i3)') flag
  x=reshape([1d0,2d0,3d0,-4d0,5d0,6d0],[2,3])
  call cross(2,3,x,c)
  write(*,'(2g14.6)') c
  call cross(2,1,x,c)
  write(*,'(2g14.6)') c
end program
"""

with tempfile.TemporaryDirectory() as tmp:
    def run(*cmd):
        return subprocess.run(cmd, cwd=tmp, text=True, capture_output=True, timeout=60)

    fixture = Path(tmp, "closed.f90")
    fixture.write_text(source)
    build = run(args.gnu, "-std=f2018", "-fcheck=all", fixture, "-o", "reference")
    assert build.returncode == 0, build
    ref = run("./reference")
    ff = run(args.candidate, fixture)
    assert ref.returncode == ff.returncode == 0 and ff.stdout == ref.stdout, (ref,ff)
    values = list(map(float, ff.stdout.split()))
    assert values[:6] == [4,2,2,5,-99,-99], values
    assert values[6:15] == [0,2,0,1,2,-99,-99,1,0], values
    assert values[-6:] == [0,0,0,0,-99,-99], values
    for old,new in [
        ("    c(j,1:j-1)=0d0", "    a(j,1:j-1)=0d0\n    c(j,1:j-1)=0d0"),
        ("  info=0", "  n=0\n  info=0"),
        ("call factor(2,a,c,flag)", "call factor(2,a,c,(flag))"),
        ("call factor(2,a,c,flag)", "call factor(2,a,a,flag)"),
        ("    avg(i)=sum", "    x(i,1)=0d0\n    avg(i)=sum"),
        ("    avg(i)=sum", "    call unknown()\n    avg(i)=sum"),
        ("call cross(2,3,x,c)", "call cross(2,3,x,x)"),
        ("c(1:m,1:n)=a(1:m,1:n)", "c(1:m,1:n)=a(1:m,2:n+1)"),
    ]:
        fixture.write_text(source.replace(old,new))
        ff = run(args.candidate, "--check", fixture)
        assert ff.returncode != 0 and not ff.stdout, (old,new,ff)
