"""Verify a closed rank-three external reporter, including middle-axis slices."""
import argparse
from pathlib import Path
import subprocess
import tempfile

parser = argparse.ArgumentParser()
parser.add_argument("--candidate", required=True)
parser.add_argument("--gnu", required=True)
args = parser.parse_args()
source = """subroutine report(l,m,n,a,title)
  implicit none
  integer :: l,m,n
  real(8) :: a(l,m,n)
  character(*) :: title
  integer :: i,j,k,lo,hi
  write(*,'(a)') trim(title)
  do k=1,n
    do lo=1,m,2
      hi=min(lo+1,m)
      write(*,'(2i4)') (j,j=lo,hi)
      do i=1,l
        write(*,'(i4,2g14.6)') i,a(i,lo:hi,k)
      end do
    end do
  end do
end subroutine
program main
  implicit none
  integer :: i
  real(8) :: a(2,3,2)
  a=reshape([(real(i,8),i=1,12)],[2,3,2])
  call report(2,3,0,a,'empty planes')
  call report(2,3,2,a,'two planes')
  print *,minval(a),maxval(a)
end program
"""
with tempfile.TemporaryDirectory() as tmp:
    def run(*cmd):
        return subprocess.run(cmd, cwd=tmp, text=True, capture_output=True, timeout=60)

    fixture = Path(tmp, "report.f90")
    fixture.write_text(source)
    build = run(args.gnu, "-std=f2018", "-fcheck=all", fixture, "-o", "reference")
    assert build.returncode == 0, build
    ref = run("./reference")
    ff = run(args.candidate, fixture)
    assert ref.returncode == ff.returncode == 0, (ref, ff)
    assert ff.stdout.split() == ref.stdout.split(), (ref,ff)
    assert ff.stdout.splitlines()[:-1] == ref.stdout.splitlines()[:-1], (ref,ff)
    assert ff.stdout.splitlines()[:2] == ["empty planes", "two planes"], ff
    assert list(map(float,ff.stdout.splitlines()[-1].split())) == [1,12], ff
    for old,new in [
        ("  write(*,'(a)')", "  a(1,1,1)=0d0\n  write(*,'(a)')"),
        ("  write(*,'(a)')", "  n=1\n  write(*,'(a)')"),
        ("  write(*,'(a)')", "  read(*,*) i\n  write(*,'(a)')"),
        ("a(l,m,n)", "a(l,n,m)"),
    ]:
        fixture.write_text(source.replace(old,new))
        ff = run(args.candidate, "--check", fixture)
        assert ff.returncode != 0 and not ff.stdout, (old,new,ff)
