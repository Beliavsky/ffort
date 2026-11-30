"""Check explicit two-dimensional input with independently sized extrema."""
import argparse
from pathlib import Path
import subprocess
import tempfile

parser = argparse.ArgumentParser()
parser.add_argument("--candidate", required=True)
parser.add_argument("--gnu", required=True)
args = parser.parse_args()
source = """subroutine row_maximum(m,n,a,b)
  implicit none
  integer :: m,n,i
  real(8) :: a(m,n),b(m)
  do i=1,m
    b(i)=maxval(a(i,1:n))
  end do
end subroutine
subroutine column_minimum(m,n,a,b)
  implicit none
  integer :: m,n,j
  real(8) :: a(m,n),b(n)
  do j=1,n
    b(j)=minval(a(1:m,j))
  end do
end subroutine
program main
  implicit none
  real(8) :: a(2,3),b(3),c(4)
  a=reshape([1d0,5d0,-2d0,7d0,4d0,-3d0],[2,3])
  b(3)=19d0
  c(4)=20d0
  call row_maximum(2,3,a,b)
  call column_minimum(2,3,a,c)
  write(*,'(4g14.6)') b
  write(*,'(4g14.6)') c
  call row_maximum(2,0,a,b)
  call column_minimum(0,3,a,c)
  write(*,'(4l1)') all(b(1:2)==-huge(1d0)),all(c(1:3)==huge(1d0)),b(3)==19d0,c(4)==20d0
  write(*,'(2g14.6)') a
end program
"""
with tempfile.TemporaryDirectory() as tmp:
    def run(*cmd):
        return subprocess.run(cmd, cwd=tmp, text=True, capture_output=True, timeout=60)
    path = Path(tmp, "axis.f90")
    path.write_text(source)
    build = run(args.gnu, "-std=f2018", "-fcheck=all", path, "-o", "reference")
    assert build.returncode == 0, build
    gnu, ff = run("./reference"), run(args.candidate, path)
    assert gnu.returncode == ff.returncode == 0 and gnu.stdout == ff.stdout, (gnu, ff)
    assert list(map(float, ff.stdout.split()[:7])) == [4,7,19,1,-2,-3,20]
    assert ff.stdout.split()[7] == "TTTT"
    for old, new in [
        ("do i=1,m", "do i=1,n"),
        ("maxval(a(i,1:n))", "maxval(a(i+1,1:n))"),
        ("maxval(a(i,1:n))", "maxval(a(i,1:m))"),
        ("    b(i)=", "    a(i,1)=0d0\n    b(i)="),
        ("row_maximum(2,3,a,b)", "row_maximum(2,3,a,(b))"),
    ]:
        path.write_text(source.replace(old, new, 1))
        ff = run(args.candidate, "--check", path)
        assert ff.returncode != 0 and not ff.stdout, (old, new, ff)

means = source.replace("row_maximum", "row_mean").replace("column_minimum", "column_mean")
means = means.replace("maxval(a(i,1:n))", "sum(a(i,1:n))/real(n,kind=8)")
means = means.replace("minval(a(1:m,j))", "sum(a(1:m,j))/real(m,kind=8)")
means = means.replace("row_mean(2,0,a,b)", "row_mean(0,3,a,b)")
means = means.replace("column_mean(0,3,a,c)", "column_mean(2,0,a,c)")
means = means.replace("all(b(1:2)==-huge(1d0)),all(c(1:3)==huge(1d0))", "b(1)==1d0,c(2)==2.5d0")
with tempfile.TemporaryDirectory() as tmp:
    path = Path(tmp, "means.f90")
    path.write_text(means)
    build = run(args.gnu, "-std=f2018", "-fcheck=all", path, "-o", "reference")
    assert build.returncode == 0, build
    gnu, ff = run("./reference"), run(args.candidate, path)
    assert gnu.returncode == ff.returncode == 0 and gnu.stdout == ff.stdout, (gnu, ff)
    assert list(map(float, ff.stdout.split()[:7])) == [1,3,19,3,2.5,0.5,20]
    assert ff.stdout.split()[7] == "TTTT"
    for old, new in [
        ("real(n,kind=8)", "real(m,kind=8)"),
        ("sum(a(i,1:n))", "sum(a(i,1:n-1))"),
    ]:
        path.write_text(means.replace(old, new, 1))
        ff = run(args.candidate, "--check", path)
        assert ff.returncode != 0 and not ff.stdout, (old, new, ff)
