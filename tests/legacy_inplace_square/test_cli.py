"""Exercise an in-place explicit square matrix kernel and its fatal branch."""
import argparse
from pathlib import Path
import subprocess
import tempfile

p = argparse.ArgumentParser()
p.add_argument("--candidate", required=True)
p.add_argument("--gnu", required=True)
args = p.parse_args()
source = """subroutine adjust(n,x)
  implicit none
  integer :: n,j
  real(8) :: x(n,n),v
  do j=1,n
    v=x(j,j)-dot_product(x(1:j-1,j),x(1:j-1,j))
    if (v<=0d0) then
      write(*,'(a)') 'invalid diagonal'
      stop 1
    end if
    x(j,j)=sqrt(v)
    x(1:j-1,j)=-x(1:j-1,j)/x(j,j)
  end do
end subroutine
program main
  implicit none
  real(8) :: x(2,3)
  x(:,1)=[4d0,2d0]
  x(:,2)=[3d0,25d0]
  x(:,3)=-99d0
  call adjust(0,x)
  call adjust(2,x)
  write(*,'(2g14.6)') x
end program
"""
with tempfile.TemporaryDirectory() as tmp:
    def run(*cmd):
        return subprocess.run(cmd, cwd=tmp, text=True, capture_output=True, timeout=60)

    fixture = Path(tmp, "adjust.f90")
    for program,status in [(source,0), (source.replace("3d0,25d0","3d0,4d0"),1)]:
        fixture.write_text(program)
        build = run(args.gnu, "-std=f2018", "-fcheck=all", fixture, "-o", "reference")
        assert build.returncode == 0, build
        ref = run("./reference")
        ff = run(args.candidate, fixture)
        assert ref.returncode == ff.returncode == status and ref.stdout == ff.stdout, (ref,ff)
        if status:
            assert ff.stdout == "invalid diagonal\n" and "STOP 1" in ff.stderr, ff
        else:
            assert list(map(float,ff.stdout.split())) == [2,2,-0.75,4,-99,-99], ff

    for old,new in [
        ("  do j=1,n", "  n=1\n  do j=1,n"),
        ("write(*,'(a)') 'invalid diagonal'", "write(*,*) x(1,1)"),
        ("    x(j,j)=sqrt(v)", "    x(j,j)=v+other(v)"),
        ("call adjust(2,x)", "call adjust(2,(x))"),
    ]:
        fixture.write_text(source.replace(old,new))
        ff = run(args.candidate, "--check", fixture)
        assert ff.returncode != 0 and not ff.stdout, (old,new,ff)
