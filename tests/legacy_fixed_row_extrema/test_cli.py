"""A mixed-extent matrix can feed fixed-vector row extrema."""
import argparse
from pathlib import Path
import subprocess
import tempfile

parser = argparse.ArgumentParser()
parser.add_argument("--candidate", required=True)
parser.add_argument("--gnu", required=True)
args = parser.parse_args()
source = """subroutine limits(n,a,b)
  implicit none
  integer :: n
  real(8) :: a(3,n), b(3)
  b(1)=minval(a(1,1:n))
  b(2)=maxval(a(2,1:n))
  b(3)=minval(a(3,1:n))
end subroutine
program main
  implicit none
  real(8) :: a(3,4),b(4)
  b(4)=12d0
  a(1,:)=[9d0,2d0,3d0,-100d0]
  a(2,:)=[-5d0,-8d0,-2d0,100d0]
  a(3,:)=[2d0,0.5d0,7d0,-101d0]
  call limits(4,a,b)
  write(*,'(3g14.6)') b(1:3)
  call limits(3,a,b)
  write(*,'(3g14.6)') b(1:3)
  write(*,'(3g14.6)') a
  call limits(0,a,b)
  print *,b(1)==huge(1d0),b(2)==-huge(1d0),b(3)==huge(1d0),b(4)==12d0
end program
"""
with tempfile.TemporaryDirectory() as tmp:
    def run(*cmd):
        return subprocess.run(cmd, cwd=tmp, text=True, capture_output=True, timeout=45)

    fixture = Path(tmp, "extrema.f90")
    fixture.write_text(source)
    build = run(args.gnu, "-std=f2018", "-fcheck=all", fixture, "-o", "reference")
    assert build.returncode == 0, build
    ref = run("./reference")
    ff = run(args.candidate, fixture)
    assert ref.returncode == ff.returncode == 0 and ref.stdout == ff.stdout, (ref, ff)
    assert list(map(float, ff.stdout.split()[:6])) == [-100,100,-101,2,-2,0.5], ff

    assert ff.stdout.split()[-4:] == ["T"]*4, ff

    for old,new in [
        ("  b(1)=minval", "  a(1,1)=0d0\n  b(1)=minval"),
        ("  b(1)=minval", "  n=1\n  b(1)=minval"),
        ("call limits(3,a,b)", "call limits(3,a,(b))"),
    ]:
        fixture.write_text(source.replace(old,new))
        ff = run(args.candidate, "--check", fixture)
        assert ff.returncode != 0 and not ff.stdout, ff

counted = source.replace(
    "  b(1)=minval(a(1,1:n))\n  b(2)=maxval(a(2,1:n))\n  b(3)=minval(a(3,1:n))",
    "  integer :: i\n  do i=1,3\n    b(i)=maxval(a(i,1:n))\n  end do",
).replace("==huge(1d0)", "==-huge(1d0)")
with tempfile.TemporaryDirectory() as tmp:
    fixture = Path(tmp, "extrema.f90")
    fixture.write_text(counted)
    build = run(args.gnu,"-std=f2018","-fcheck=all",fixture,"-o","reference")
    assert build.returncode == 0, build
    ref = run("./reference")
    ff = run(args.candidate,fixture)
    assert ref.returncode == ff.returncode == 0 and ref.stdout == ff.stdout, (ref,ff)
    assert list(map(float,ff.stdout.split()[:6])) == [9,100,7,9,-2,7], ff
    assert ff.stdout.split()[-4:] == ["T"]*4, ff
    for old,new in [
        ("a(i,1:n)", "a(i+1,1:n)"),
        ("do i=1,3", "do i=1,n"),
        ("    b(i)=", "    n=n+1\n    b(i)="),
    ]:
        fixture.write_text(counted.replace(old,new))
        ff=run(args.candidate,"--check",fixture)
        assert ff.returncode != 0 and not ff.stdout, (old,new,ff)
