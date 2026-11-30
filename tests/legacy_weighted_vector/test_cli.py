"""Exercise a checked weighted sum with omitted-INTENT vector and scalar dummies."""
import argparse
from pathlib import Path
import subprocess
import tempfile

parser = argparse.ArgumentParser()
parser.add_argument("--candidate", required=True)
parser.add_argument("--gnu", required=True)
args = parser.parse_args()
source = """subroutine mix(n,alpha,a,beta,b,c)
  implicit none
  integer :: n
  real(8) :: alpha,beta,a(n),b(n),c(n)
  c(1:n)=alpha*a(1:n)+b(1:n)*beta
end subroutine
program main
  implicit none
  real(8) :: a(4),b(4),c(4)
  a=[-2d0,0d0,5d0,41d0]
  b=[4d0,-3d0,2d0,42d0]
  c=43d0
  call mix(3,2d0,a,-.5d0,b,c)
  call mix(0,2d0,a,-.5d0,b,c)
  write(*,'(4f10.4)') c
  call mix(3,.25d0,a,.75d0,a,c)
  write(*,'(4f10.4)') c,a,b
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
    assert list(map(float,ff.stdout.split())) == [-6,1.5,9,43,-2,0,5,43,-2,0,5,41,4,-3,2,42]
    for old,new in [
        ("  c(1:n)", "  alpha=0d0\n  c(1:n)"),
        ("  c(1:n)", "  b(1)=0d0\n  c(1:n)"),
        ("b(1:n)*beta", "b(2:n+1)*beta"),
        ("-.5d0,b,c)", "-.5d0,b,(c))"),
        ("-.5d0,b,c)", "-.5d0,b,a)"),
        ("-.5d0,b,c)", "-.5d0,b,b)"),
    ]:
        fixture.write_text(source.replace(old,new))
        ff = run(args.candidate, "--check", fixture)
        assert ff.returncode != 0 and not ff.stdout, (old,new,ff)
