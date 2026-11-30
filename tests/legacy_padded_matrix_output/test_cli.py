"""Copy logical rows into a destination with an independent leading dimension."""
import argparse
from pathlib import Path
import subprocess
import tempfile

parser = argparse.ArgumentParser()
parser.add_argument("--candidate", required=True)
parser.add_argument("--gnu", required=True)
args = parser.parse_args()
source = """subroutine copy_into_padding(ld,m,n,a,b)
  implicit none
  integer :: ld,m,n
  real(8) :: a(m,n),b(ld,n)
  b(1:m,1:n)=a(1:m,1:n)
end subroutine
program main
  implicit none
  real(8) :: a(2,4),b(4,4)
  a(:,1)=[1d0,2d0]
  a(:,2)=[3d0,4d0]
  a(:,3)=[5d0,6d0]
  a(:,4)=99d0
  b=-99d0
  call copy_into_padding(4,2,3,a,b)
  call copy_into_padding(4,0,3,a,b)
  call copy_into_padding(4,2,0,a,b)
  write(*,'(4g14.6)') b
  write(*,'(2g14.6)') a
end program
"""
with tempfile.TemporaryDirectory() as tmp:
    def run(*cmd):
        return subprocess.run(cmd, cwd=tmp, text=True, capture_output=True, timeout=60)

    fixture = Path(tmp, "copy.f90")
    fixture.write_text(source)
    build = run(args.gnu, "-std=f2018", "-fcheck=all", fixture, "-o", "reference")
    assert build.returncode == 0, build
    ref = run("./reference")
    ff = run(args.candidate, fixture)
    assert ref.returncode == ff.returncode == 0 and ff.stdout == ref.stdout, (ref,ff)
    assert list(map(float,ff.stdout.split())) == [1,2,-99,-99,3,4,-99,-99,5,6,-99,-99,-99,-99,-99,-99,1,2,3,4,5,6,99,99]
    for old,new in [
        ("=a(1:m,1:n)", "=a(2:m+1,1:n)"),
        ("  b(1:m", "  ld=1\n  b(1:m"),
        ("  b(1:m", "  a(1,1)=0d0\n  b(1:m"),
        ("4,2,3,a,b)", "4,2,3,a,(b))"),
    ]:
        fixture.write_text(source.replace(old,new))
        ff = run(args.candidate, "--check", fixture)
        assert ff.returncode != 0 and not ff.stdout, (old,new,ff)

    bad_extent = source.replace("copy_into_padding(4,2,3,a,b)", "copy_into_padding(1,2,3,a,b)")
    fixture.write_text(bad_extent)
    ff = run(args.candidate, fixture)
    assert ff.returncode != 0 and not ff.stdout and "bound" in ff.stderr.lower(), ff

    shared = source.replace("copy_into_padding(4,2,3,a,b)", "copy_into_padding(4,2,3,a,a)")
    fixture.write_text(shared)
    ff = run(args.candidate, fixture)
    assert ff.returncode != 0 and not ff.stdout, ff
