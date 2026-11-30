"""Check a readonly legacy matrix with two writable index scalars."""
import argparse
from pathlib import Path
import subprocess
import tempfile

parser = argparse.ArgumentParser()
parser.add_argument("--candidate", required=True)
parser.add_argument("--gnu", required=True)
args = parser.parse_args()
source = """subroutine locate(m,n,a,ii,jj)
  implicit none
  integer :: m,n,ii,jj,i,j
  real(8) :: a(m,n)
  ii=-1
  jj=-1
  do j=1,n
    do i=1,m
      if (i==1 .and. j==1) then
        ii=i
        jj=j
      else if (a(ii,jj)<a(i,j)) then
        ii=i
        jj=j
      end if
    end do
  end do
end subroutine
program main
  implicit none
  real(8) :: a(2,3)
  integer :: i,j,n
  n=3
  a=reshape([1d0,-5d0,7d0,-5d0,7d0,-3d0],[2,3])
  call locate(2,n,a,i,j)
  write(*,'(2i4)') i,j
  call locate(0,n,a,i,j)
  write(*,'(2i4)') i,j
  write(*,'(2g14.6)') a
end program
"""
with tempfile.TemporaryDirectory() as tmp:
    def run(*cmd):
        return subprocess.run(cmd, cwd=tmp, text=True, capture_output=True, timeout=60)
    path = Path(tmp, "indices.f90")
    path.write_text(source)
    build = run(args.gnu, "-std=f2018", "-fcheck=all", path, "-o", "reference")
    assert build.returncode == 0, build
    gnu, ff = run("./reference"), run(args.candidate, path)
    assert gnu.returncode == ff.returncode == 0 and gnu.stdout == ff.stdout, (gnu, ff)
    assert list(map(float, ff.stdout.split())) == [1,2,-1,-1,1,-5,7,-5,7,-3]
    for old, new in [
        ("locate(2,n,a,i,j)", "locate(2,n,a,i,i)"),
        ("locate(2,n,a,i,j)", "locate(2,n,a,i,n)"),
        ("locate(2,n,a,i,j)", "locate(2,n,a,i,(j))"),
        ("  ii=-1", "  a(1,1)=0d0\n  ii=-1"),
    ]:
        path.write_text(source.replace(old, new, 1))
        ff = run(args.candidate, "--check", path)
        assert ff.returncode != 0 and not ff.stdout, (old, new, ff)
