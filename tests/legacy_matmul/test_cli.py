"""Test legacy explicit-shape MATMUL output and its association guards."""
import argparse
from pathlib import Path
import subprocess
import tempfile

parser = argparse.ArgumentParser()
parser.add_argument("--candidate", required=True)
parser.add_argument("--gnu", required=True)
args = parser.parse_args()
source = """subroutine mm(m,k,n,a,b,c)
  implicit none
  integer :: m,k,n
  real(8) :: a(m,k),b(k,n),c(m,n)
  c(1:m,1:n)=matmul(a(1:m,1:k),b(1:k,1:n))
end subroutine
subroutine mmt(m,k,n,a,b,c)
  implicit none
  integer :: m,k,n
  real(8) :: a(m,k),b(n,k),c(m,n)
  c(1:m,1:n)=matmul(a(1:m,1:k),transpose(b(1:n,1:k)))
end subroutine
subroutine mtm(m,k,n,a,b,c)
  implicit none
  integer :: m,k,n
  real(8) :: a(k,m),b(k,n),c(m,n)
  c(1:m,1:n)=matmul(transpose(a(1:k,1:m)),b(1:k,1:n))
end subroutine
subroutine mv(m,n,a,b,c)
  implicit none
  integer :: m,n
  real(8) :: a(m,n),b(n),c(m)
  c(1:m)=matmul(a(1:m,1:n),b(1:n))
end subroutine
subroutine mtv(m,n,a,b,c)
  implicit none
  integer :: m,n
  real(8) :: a(m,n),b(m),c(n)
  c(1:n)=matmul(transpose(a(1:m,1:n)),b(1:m))
end subroutine
program main
  implicit none
  real(8) :: a(2,3),at(3,2),b(3,2),bt(2,3),c(2,3),x(3),y(4)
  a=reshape([1d0,2d0,3d0,4d0,5d0,6d0],[2,3])
  b=reshape([1d0,0d0,2d0,-2d0,1d0,3d0],[3,2])
  at=transpose(a)
  bt=transpose(b)
  x=[10d0,20d0,30d0]
  c(:,3)=999d0
  call mm(2,3,2,a,b,c)
  write(*,'(2g14.6)') c
  call mmt(2,3,2,a,bt,c)
  write(*,'(2g14.6)') c
  call mtm(2,3,2,at,b,c)
  write(*,'(2g14.6)') c
  call mm(2,0,2,a,b,c)
  write(*,'(2g14.6)') c
  y=700d0
  call mv(2,3,a,x,y)
  write(*,'(4g14.6)') y
  y=700d0
  call mtv(2,3,a,x,y)
  write(*,'(4g14.6)') y
end program
"""
with tempfile.TemporaryDirectory() as tmp:
    def run(*cmd):
        return subprocess.run(cmd, cwd=tmp, text=True, capture_output=True, timeout=60)
    path = Path(tmp, "matmul.f90")
    path.write_text(source)
    build = run(args.gnu, "-std=f2018", "-fcheck=all", path, "-o", "reference")
    assert build.returncode == 0, build
    gnu, ff = run("./reference"), run(args.candidate, path)
    assert gnu.returncode == ff.returncode == 0 and gnu.stdout == ff.stdout, (gnu, ff)
    assert list(map(float, ff.stdout.split())) == [11,14,16,18,999,999]*3+[0,0,0,0,999,999]+[220,280,700,700,50,110,170,700]
    for old, new in [
        ("mm(2,3,2,a,b,c)", "mm(2,3,2,a,b,a)"),
        ("mm(2,3,2,a,b,c)", "mm(2,3,2,a,b,(c))"),
        ("b(1:k,1:n))", "b(1:k,1:n-1))"),
        ("  c(1:m,1:n)=matmul(a", "  a(1,1)=0d0\n  c(1:m,1:n)=matmul(a"),
    ]:
        path.write_text(source.replace(old,new,1))
        ff = run(args.candidate, "--check", path)
        assert ff.returncode != 0 and not ff.stdout, (old,new,ff)
    path.write_text(source.replace("mm(2,3,2,a,b,c)", "mm(2,4,2,a,b,c)"))
    ff = run(args.candidate,path)
    assert ff.returncode != 0 and not ff.stdout and "Backtrace" not in ff.stderr, ff
