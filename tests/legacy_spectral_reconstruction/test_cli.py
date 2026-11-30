"""Check read-only values/vectors and a distinct dynamic square output."""
import argparse
from pathlib import Path
import subprocess
import tempfile

parser=argparse.ArgumentParser()
parser.add_argument("--candidate",required=True)
parser.add_argument("--gnu",required=True)
args=parser.parse_args()
source="""subroutine rebuild(n,ev,q,a)
  implicit none
  integer :: n
  integer :: i,j,k
  real(8) :: ev(n), q(n,n), a(n,n)
  a(1:n,1:n)=0d0
  do j=1,n
    do i=1,n
      do k=1,n
        a(i,j)=a(i,j)+q(i,k)*ev(k)*q(j,k)
      end do
    end do
  end do
end subroutine
program main
  implicit none
  real(8) :: ev(3),q(2,3),a(2,3)
  ev=[2d0,7d0,41d0]
  q=reshape([0.6d0,0.8d0,-0.8d0,0.6d0,42d0,42d0],[2,3])
  a=43d0
  call rebuild(2,ev,q,a)
  write(*,'(3f12.5)') a,q,ev
  call rebuild(0,ev,q,a)
  write(*,'(3f12.5)') a
end program
"""
with tempfile.TemporaryDirectory() as tmp:
    def run(*cmd):
        return subprocess.run(cmd,cwd=tmp,text=True,capture_output=True,timeout=60)
    path=Path(tmp,"rebuild.f90")
    path.write_text(source)
    g=run(args.gnu,"-std=f2018","-fcheck=all",path,"-o","reference")
    assert g.returncode==0,g
    g,f=run("./reference"),run(args.candidate,path)
    assert g.returncode==f.returncode==0 and g.stdout==f.stdout,(g,f)
    mat=[5.2,-2.4,-2.4,3.8,43,43]
    assert list(map(float,f.stdout.split()))==mat+[.6,.8,-.8,.6,42,42,2,7,41]+mat,f
    for old,new in [
        ("call rebuild(2,ev,q,a)", "call rebuild(2,ev,q,q)"),
        ("call rebuild(2,ev,q,a)", "call rebuild(2,ev,q,a+1d0)"),
        ("  a(1:n,1:n)=0d0", "  a(1:n,1:n)=0d0\n  q(1,1)=0d0"),
        ("  a(1:n,1:n)=0d0", "  a(1:n,1:n)=0d0\n  ev(1)=0d0"),
        ("  a(1:n,1:n)=0d0", "  a(1:n,1:n)=1d0"),
    ]:
        path.write_text(source.replace(old,new,1))
        f=run(args.candidate,"--check",path)
        assert f.returncode!=0 and not f.stdout,(old,new,f)
