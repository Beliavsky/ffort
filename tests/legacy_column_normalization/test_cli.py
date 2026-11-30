"""Check an external routine's bounded in-place normalization and copyback."""
import argparse
from pathlib import Path
import subprocess
import tempfile

parser = argparse.ArgumentParser()
parser.add_argument("--candidate", required=True)
parser.add_argument("--gnu", required=True)
args = parser.parse_args()
source = """subroutine normalize(n,x)
  implicit none
  integer :: n,i
  real(8) :: norm,x(3,n)
  do i=1,n
    norm=sqrt(sum(x(1:3,i)**2))
    if (norm/=0d0) then
      x(1:3,i)=x(1:3,i)/norm
    end if
  end do
  return
end subroutine
program main
  implicit none
  real(8) :: x(3,4)
  x(:,1)=[3d0,4d0,0d0]
  x(:,2)=0d0
  x(:,3)=[-2d0,1d0,2d0]
  x(:,4)=[9d0,8d0,7d0]
  call normalize(0,x)
  write(*,'(3g14.6)') x
  call normalize(3,x)
  write(*,'(3g14.6)') x
end program
"""

with tempfile.TemporaryDirectory() as tmp:
    def run(*cmd):
        return subprocess.run(cmd, cwd=tmp, text=True, capture_output=True, timeout=60)

    fixture = Path(tmp, "normalize.f90")
    for program in [source, source.replace("x(3,n)", "x(k,n)").replace(
        "  real(8) :: norm", "  integer, parameter :: k=3\n  real(8) :: norm"
    ).replace("x(1:3,i)", "x(1:k,i)")]:
        fixture.write_text(program)
        build = run(args.gnu, "-std=f2018", "-fcheck=all", fixture, "-o", "reference")
        assert build.returncode == 0, build
        ref = run("./reference")
        ff = run(args.candidate, fixture)
        assert ref.returncode == ff.returncode == 0 and ref.stdout == ff.stdout, (ref, ff)
        values = list(map(float, ff.stdout.split()))
        assert values[:12] == [3,4,0,0,0,0,-2,1,2,9,8,7]
        assert values[12:18] == [0.6,0.8,0,0,0,0]
        assert values[-3:] == [9,8,7]

    for old,new in [
        ("do i=1,n", "do i=1,n+1"),
        ("x(1:3,i)=x", "x(1:3,i+1)=x"),
        ("=x(1:3,i)/norm", "=x(1:3,i+1)/norm"),
        ("sqrt(sum(x(1:3,i)**2))", "sqrt(sum(x(1:3,i+1)**2))"),
        ("    norm=sqrt", "    n=n+1\n    norm=sqrt"),
        ("norm/=0d0", "norm==0d0"),
        ("normalize(3,x)", "normalize(3,(x))"),
    ]:
        fixture.write_text(source.replace(old,new))
        ff = run(args.candidate, "--check", fixture)
        assert ff.returncode != 0 and not ff.stdout, (old,new,ff)
