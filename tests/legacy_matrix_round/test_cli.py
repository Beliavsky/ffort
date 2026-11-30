"""Test in-place NINT and REAL conversion on a legacy explicit matrix."""
import argparse
from pathlib import Path
import subprocess
import tempfile

parser = argparse.ArgumentParser()
parser.add_argument("--candidate", required=True)
parser.add_argument("--gnu", required=True)
args = parser.parse_args()
source = """subroutine round_matrix(m,n,a)
  implicit none
  integer :: m,n
  real(8) :: a(m,n)
  a(1:m,1:n)=real(nint(a(1:m,1:n)),kind=8)
end subroutine
program main
  implicit none
  real(8) :: a(2,4)
  a=reshape([-2.5d0,-1.4d0,-0.5d0,0.49d0,0.5d0,2.5d0,9.6d0,-9.6d0],[2,4])
  call round_matrix(2,3,a)
  call round_matrix(0,3,a)
  call round_matrix(2,0,a)
  write(*,'(2g14.6)') a
end program
"""
with tempfile.TemporaryDirectory() as tmp:
    def run(*cmd):
        return subprocess.run(cmd, cwd=tmp, text=True, capture_output=True, timeout=60)
    path = Path(tmp, "round.f90")
    path.write_text(source)
    build = run(args.gnu, "-std=f2018", "-fcheck=all", path, "-o", "reference")
    assert build.returncode == 0, build
    gnu, ff = run("./reference"), run(args.candidate, path)
    assert gnu.returncode == ff.returncode == 0 and gnu.stdout == ff.stdout, (gnu, ff)
    assert list(map(float, ff.stdout.split())) == [-3,-1,-1,0,1,3,9.6,-9.6]
    for old, new in [
        ("round_matrix(2,3,a)", "round_matrix(2,3,(a))"),
        ("nint(a(1:m,1:n))", "nint(a(1:m,1:n-1))"),
        ("  a(1:m,1:n)=", "  n=m\n  a(1:m,1:n)="),
    ]:
        path.write_text(source.replace(old,new,1))
        ff = run(args.candidate,"--check",path)
        assert ff.returncode != 0 and not ff.stdout, (old,new,ff)
    path.write_text(source.replace("-2.5d0","2147483647.5d0"))
    ff = run(args.candidate,path)
    assert ff.returncode != 0 and not ff.stdout and "Backtrace" not in ff.stderr, ff
