"""Verify independently sized explicit-shape kernels and closed casts."""
import argparse
from pathlib import Path
import subprocess
import tempfile

p = argparse.ArgumentParser()
p.add_argument("--candidate", required=True)
p.add_argument("--gnu", required=True)
args = p.parse_args()
source = """subroutine resample(m,n,a,nr,nc,b)
  implicit none
  integer :: m,n,nr,nc,i,j,k,l
  real(8) :: a(m,n), b(nr,nc), u, v
  do j=1,nc
    v=0.5d0
    if (nc>1) v=real(j-1,kind=8)/real(nc-1,kind=8)
    do i=1,nr
      u=0.5d0
      if (nr>1) u=real(i-1,kind=8)/real(nr-1,kind=8)
      k=1+int(u*real(m-1,kind=8))
      l=1+int(v*real(n-1,kind=8))
      b(i,j)=a(k,l)+4d0*u+8d0*v+8d0*u*v
    end do
  end do
end subroutine
program main
  implicit none
  real(8) :: a(2,2), r(1,4), c(3,2)
  a=reshape([1d0,5d0,9d0,21d0],[2,2])
  r=-97d0
  c=-98d0
  call resample(2,2,a,1,3,r)
  call resample(2,2,a,3,1,c)
  call resample(2,2,a,1,0,r)
  call resample(2,2,a,0,1,c)
  write(*,'(4g14.6)') r
  write(*,'(3g14.6)') c
  write(*,'(4g14.6)') a
end program
"""
with tempfile.TemporaryDirectory() as tmp:
    def run(*cmd):
        return subprocess.run(cmd, cwd=tmp, text=True, capture_output=True, timeout=60)
    path = Path(tmp, "resample.f90")
    path.write_text(source)
    build = run(args.gnu, "-std=f2018", "-fcheck=all", path, "-o", "reference")
    assert build.returncode == 0, build
    ref, result = run("./reference"), run(args.candidate, path)
    assert ref.returncode == result.returncode == 0 and ref.stdout == result.stdout, (ref,result)
    assert list(map(float,result.stdout.split())) == [3,9,23,-97,5,9,17,-98,-98,-98,1,5,9,21]
    for before, after in [
        ("  do j=1,nc", "  m=1\n  do j=1,nc"),
        ("  do j=1,nc", "  nc=1\n  do j=1,nc"),
        ("  do j=1,nc", "  a(1,1)=7d0\n  do j=1,nc"),
        ("  do j=1,nc", "  call unknown()\n  do j=1,nc"),
        ("a,1,3,r)", "a,1,3,(r))"),
        ("a,1,3,r)", "a,1,3,a)"),
    ]:
        path.write_text(source.replace(before,after,1))
        result = run(args.candidate, "--check", path)
        assert result.returncode != 0 and not result.stdout, (before,after,result)
