"""Exercise a checked weighted sum with omitted-INTENT matrix and scalar dummies."""
import argparse
from pathlib import Path
import subprocess
import tempfile

parser = argparse.ArgumentParser()
parser.add_argument("--candidate", required=True)
parser.add_argument("--gnu", required=True)
args = parser.parse_args()
source = """subroutine mix(m,n,alpha,a,beta,b,c)
  implicit none
  integer :: m,n
  real(8) :: alpha,beta,a(m,n),b(m,n),c(m,n)
  c(1:m,1:n)=alpha*a(1:m,1:n)+b(1:m,1:n)*beta
end subroutine
program main
  implicit none
  real(8) :: a(2,2), b(2,2), c(2,3)
  a=reshape([1d0,2d0,3d0,4d0],[2,2])
  b=reshape([5d0,6d0,7d0,8d0],[2,2])
  c=-99d0
  call mix(2,2,2d0,a,-1d0,b,c)
  write(*,'(2g14.6)') c
  call mix(2,2,0.5d0,a,1.5d0,a,c)
  call mix(2,0,3d0,a,3d0,b,c)
  call mix(0,2,3d0,a,3d0,b,c)
  write(*,'(2g14.6)') c
end program
"""
with tempfile.TemporaryDirectory() as tmp:
    def run(*cmd):
        return subprocess.run(cmd, cwd=tmp, text=True, capture_output=True, timeout=60)

    fixture = Path(tmp, "mix.f90")
    fixture.write_text(source)
    build = run(args.gnu, "-std=f2018", "-fcheck=all", fixture, "-o", "reference")
    assert build.returncode == 0, build
    ref = run("./reference")
    ff = run(args.candidate, fixture)
    assert ref.returncode == ff.returncode == 0 and ff.stdout == ref.stdout, (ref,ff)
    assert list(map(float,ff.stdout.split())) == [-3,-2,-1,0,-99,-99,2,4,6,8,-99,-99]
    for old,new in [
        ("  c(1:m", "  alpha=0d0\n  c(1:m"),
        ("  c(1:m", "  b(1,1)=0d0\n  c(1:m"),
        ("b(1:m,1:n)*beta", "b(2:m+1,1:n)*beta"),
        ("-1d0,b,c)", "-1d0,b,(c))"),
        ("-1d0,b,c)", "-1d0,b,a)"),
    ]:
        fixture.write_text(source.replace(old,new))
        ff = run(args.candidate, "--check", fixture)
        assert ff.returncode != 0 and not ff.stdout, (old,new,ff)
