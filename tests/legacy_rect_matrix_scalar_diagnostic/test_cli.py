"""Test a rectangular legacy matrix-to-scalar diagnostic with TRANSPOSE."""
import argparse
from pathlib import Path
import subprocess
import tempfile

parser = argparse.ArgumentParser()
parser.add_argument("--candidate", required=True)
parser.add_argument("--gnu", required=True)
args = parser.parse_args()
source = """subroutine symmetry_error(m,n,a,residual)
  implicit none
  integer :: m,n
  real(8) :: a(m,n), residual, value
  if (m/=n) then
    value=huge(value)
  else
    value=sqrt(sum(abs(a(1:m,1:n)-transpose(a(1:m,1:n)))**2))
  end if
  residual=value
end subroutine
program main
  implicit none
  real(8) :: a(2,3),residual
  a=reshape([1d0,4d0,2d0,1d0,11d0,12d0],[2,3])
  call symmetry_error(2,2,a,residual)
  write(*,'(l1)') abs(residual-sqrt(8d0))<1d-14
  call symmetry_error(2,3,a,residual)
  write(*,'(l1)') residual==huge(residual)
  call symmetry_error(0,0,a,residual)
  write(*,'(l1)') residual==0d0
  write(*,'(2g14.6)') a
end program
"""
with tempfile.TemporaryDirectory() as tmp:
    def run(*cmd):
        return subprocess.run(cmd, cwd=tmp, text=True, capture_output=True, timeout=60)
    path = Path(tmp, "diagnostic.f90")
    path.write_text(source)
    build = run(args.gnu, "-std=f2018", "-fcheck=all", path, "-o", "reference")
    assert build.returncode == 0, build
    gnu, ff = run("./reference"), run(args.candidate, path)
    assert gnu.returncode == ff.returncode == 0 and gnu.stdout == ff.stdout, (gnu, ff)
    assert ff.stdout.split()[:3] == ["T", "T", "T"], ff
    for old, new in [
        ("symmetry_error(2,2,a,residual)", "symmetry_error(2,2,a,a(1,1))"),
        ("symmetry_error(2,2,a,residual)", "symmetry_error(2,2,a,(residual))"),
        ("    value=huge(value)", "    a(1,1)=0d0\n    value=huge(value)"),
        ("transpose(a(1:m,1:n))", "transpose(a(1:m,1:n-1))"),
    ]:
        path.write_text(source.replace(old, new, 1))
        ff = run(args.candidate, "--check", path)
        assert ff.returncode != 0 and not ff.stdout, (old, new, ff)
