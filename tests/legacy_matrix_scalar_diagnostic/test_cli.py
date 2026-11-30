"""Test a read-only explicit matrix and a distinct read-write scalar."""
import argparse
from pathlib import Path
import subprocess
import tempfile

parser = argparse.ArgumentParser()
parser.add_argument("--candidate", required=True)
parser.add_argument("--gnu", required=True)
args = parser.parse_args()
source = """subroutine identity_error(n,a,residual)
  implicit none
  integer :: n,i,j
  real(8) :: a(n,n),residual,value
  value=0d0
  do i=1,n
    do j=1,n
      if (i==j) then
        value=value+(a(i,j)-1d0)**2
      else
        value=value+a(i,j)**2
      end if
    end do
  end do
  residual=sqrt(residual)
  residual=value
end subroutine
program main
  implicit none
  real(8) :: a(2,2),residual
  a=reshape([2d0,3d0,4d0,1d0],[2,2])
  residual=0d0
  call identity_error(2,a,residual)
  write(*,'(g14.6)') residual
  call identity_error(0,a,residual)
  write(*,'(g14.6)') residual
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
    assert list(map(float, ff.stdout.split())) == [26, 0, 2, 3, 4, 1]
    for old, new in [
        ("identity_error(2,a,residual)", "identity_error(2,a,a(1,1))"),
        ("identity_error(2,a,residual)", "identity_error(2,a,(residual))"),
        ("  residual=value", "  a(1,1)=0d0\n  residual=value"),
    ]:
        path.write_text(source.replace(old, new, 1))
        ff = run(args.candidate, "--check", path)
        assert ff.returncode != 0 and not ff.stdout, (old, new, ff)
    path.write_text(source.replace("  residual=0d0\n", "", 1))
    ff = run(args.candidate, path)
    assert ff.returncode != 0 and "uninitial" in ff.stderr.lower(), ff
