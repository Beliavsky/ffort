"""Exercise counted explicit-shape fills with three derived extents."""
import argparse
from pathlib import Path
import subprocess
import tempfile

parser = argparse.ArgumentParser()
parser.add_argument("--candidate", required=True)
parser.add_argument("--gnu", required=True)
args = parser.parse_args()
source = """subroutine fill(l,m,n,x,lf,mf,nf,y)
  implicit none
  integer :: l,m,n,lf,mf,nf,i,j,k,d,e,f
  real(8) :: x(l,m,n), y((l-1)*(lf+1)+1,(m-1)*(mf+1)+1,(n-1)*(nf+1)+1)
  real(8) :: bias
  d=(l-1)*(lf+1)+1
  e=(m-1)*(mf+1)+1
  f=(n-1)*(nf+1)+1
  do k=1,f
    do j=1,e
      do i=1,d
        bias=real(i+j+k,kind=8)
        if (i/=1) bias=bias+0.5d0
        y(i,j,k)=x(1,1,1)+bias
      end do
    end do
  end do
end subroutine
program main
  implicit none
  real(8) :: x(2,3,2), y(2,5,5)
  x=1d0
  y=-99d0
  call fill(2,3,2,x,0,1,2,y)
  write(*,'(2g14.6)') y
  print *,minval(x),maxval(x)
end program
"""
with tempfile.TemporaryDirectory() as tmp:
    def run(*cmd):
        return subprocess.run(cmd, cwd=tmp, text=True, capture_output=True, timeout=60)

    fixture = Path(tmp, "expansion.f90")
    fixture.write_text(source)
    build = run(args.gnu, "-std=f2018", "-fcheck=all", fixture, "-o", "reference")
    assert build.returncode == 0, build
    ref = run("./reference")
    ff = run(args.candidate, fixture)
    assert ref.returncode == ff.returncode == 0, (ref, ff)
    vals = list(map(float,ff.stdout.split()))
    assert vals == list(map(float,ref.stdout.split())), (ref,ff)
    assert vals[:4] == [4,5.5,5,6.5] and vals[40:] == [-99]*10+[1,1], vals
    for old,new in [
        ("  d=(l", "  x(1,1,1)=1d0\n  d=(l"),
        ("  d=(l", "  lf=1\n  d=(l"),
        ("  d=(l", "  call other()\n  d=(l"),
        ("1,2,y)", "1,2,(y))"),
        ("(m-1)*(mf+1)+1,(n", "(m-1)*(nf+1)+1,(n"),
    ]:
        fixture.write_text(source.replace(old,new))
        ff = run(args.candidate, "--check", fixture)
        assert ff.returncode != 0 and not ff.stdout, (old,new,ff)
