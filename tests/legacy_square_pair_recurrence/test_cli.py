"""Check a legacy explicit-matrix recurrence with separate output storage."""
import argparse
from pathlib import Path
import subprocess
import tempfile

parser = argparse.ArgumentParser()
parser.add_argument("--candidate", required=True)
parser.add_argument("--gnu", required=True)
args = parser.parse_args()
source = """subroutine invert(n,a,b)
  implicit none
  integer :: n,i,j
  real(8) :: a(n,n),b(n,n)
  do j=1,n
    do i=1,n
      if (i<j) then
        b(i,j)=0d0
      else if (i==j) then
        b(i,j)=1d0/a(i,j)
      else
        b(i,j)=-dot_product(a(i,1:i-1),b(1:i-1,j))/a(i,i)
      end if
    end do
  end do
end subroutine
program main
  implicit none
  real(8) :: a(3,3),b(3,4)
  a=reshape([2d0,4d0,3d0,0d0,4d0,8d0,0d0,0d0,2d0],[3,3])
  b(:,4)=17d0
  call invert(3,a,b)
  call invert(0,a,b)
  write(*,'(3g14.6)') b,a
end program
"""
with tempfile.TemporaryDirectory() as tmp:
    def run(*cmd):
        return subprocess.run(cmd, cwd=tmp, text=True, capture_output=True, timeout=60)
    path = Path(tmp, "invert.f90")
    path.write_text(source)
    build = run(args.gnu, "-std=f2018", "-fcheck=all", path, "-o", "reference")
    assert build.returncode == 0, build
    gnu, ff = run("./reference"), run(args.candidate, path)
    assert gnu.returncode == ff.returncode == 0 and gnu.stdout == ff.stdout, (gnu, ff)
    expected = [0.5,-0.5,1.25,0,0.25,-1,0,0,0.5,17,17,17,2,4,3,0,4,8,0,0,2]
    assert list(map(float, ff.stdout.split())) == expected
    for old, new in [
        ("invert(3,a,b)", "invert(3,a,a)"),
        ("invert(3,a,b)", "invert(3,a,(b))"),
        ("  do j=1,n", "  a(1,1)=0d0\n  do j=1,n"),
    ]:
        path.write_text(source.replace(old, new, 1))
        ff = run(args.candidate, "--check", path)
        assert ff.returncode != 0 and not ff.stdout, (old, new, ff)
    path.write_text(source.replace("invert(3,a,b)", "invert(4,a,b)"))
    ff = run(args.candidate, path)
    assert ff.returncode != 0 and not ff.stdout and "Backtrace" not in ff.stderr, ff
