"""Test formatted matrix output using a private internally written format."""
import argparse
from pathlib import Path
import subprocess
import tempfile

parser = argparse.ArgumentParser()
parser.add_argument("--candidate", required=True)
parser.add_argument("--gnu", required=True)
args = parser.parse_args()
source = """function magnitude(x)
  implicit none
  real(8) :: x, magnitude
  magnitude=log10(abs(x))
end function
subroutine show_matrix(m,n,a)
  implicit none
  integer :: m,n,i,j,w
  real(8) :: a(m,n),biggest,magnitude
  character(10) :: fmt_line
  logical :: all_integer
  biggest=maxval(abs(a(1:m,1:n)))
  w=int(magnitude(biggest))+3
  write(fmt_line,'(''('',i2,''I'',i2,'')'')') n,w
  do i=1,m
    all_integer=.true.
    do j=1,n
      if(a(i,j)/=real(int(a(i,j)),kind=8)) all_integer=.false.
    end do
    if (all_integer) then
      write(*,fmt_line) (int(a(i,j)),j=1,n)
    else
      write(*,'(4g14.6)') a(i,1:n)
    end if
  end do
end subroutine
program main
  implicit none
  real(8) :: a(2,4)
  a=reshape([1d0,-2d0,3d0,4.25d0,5d0,-6d0,10d0,8d0],[2,4])
  call show_matrix(2,4,a)
  write(*,'(2g14.6)') a
end program
"""
with tempfile.TemporaryDirectory() as tmp:
    def run(*cmd):
        return subprocess.run(cmd,cwd=tmp,text=True,capture_output=True,timeout=60)
    path=Path(tmp,"report.f90")
    path.write_text(source)
    g=run(args.gnu,"-std=f2018","-fcheck=all",path,"-o","reference")
    assert g.returncode==0,g
    g,f=run("./reference"),run(args.candidate,path)
    assert g.returncode==f.returncode==0 and g.stdout==f.stdout,(g,f)
    assert f.stdout.splitlines()[0]=="   1   3   5  10"
    for old,new in [
        ("  biggest=maxval", "  a(1,1)=0d0\n  biggest=maxval"),
        ("  biggest=maxval", "  n=m\n  biggest=maxval"),
        ("write(*,fmt_line)", "write(19,fmt_line)"),
        ("  magnitude=log10", "  x=10d0\n  magnitude=log10"),
    ]:
        path.write_text(source.replace(old,new,1))
        f=run(args.candidate,"--check",path)
        assert f.returncode != 0 and not f.stdout,(old,new,f)
