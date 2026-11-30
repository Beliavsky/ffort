"""Check row replacement and in-place scaling for legacy explicit matrices."""
import argparse
from pathlib import Path
import subprocess
import tempfile

parser=argparse.ArgumentParser()
parser.add_argument("--candidate",required=True)
parser.add_argument("--gnu",required=True)
args=parser.parse_args()
source="""subroutine copy_row(m,n,i,u,a)
  implicit none
  integer :: m,n,i
  real(8) :: u(n),a(m,n)
  a(i,1:n)=u(1:n)
end subroutine
subroutine set_row(i,u,m,n,a)
  implicit none
  integer :: m,n,i
  real(8) :: u(n),a(m,n)
  a(i,1:n)=u(1:n)
end subroutine
subroutine scale_matrix(m,n,s,a)
  implicit none
  integer :: m,n
  real(8) :: s,a(m,n)
  a(1:m,1:n)=a(1:m,1:n)*s
end subroutine
program main
  implicit none
  real(8) :: a(3,4),u(5),v(5)
  a=-91d0
  u=[4d0,2d0,-3d0,700d0,701d0]
  v=[9d0,-8d0,7d0,800d0,801d0]
  call copy_row(3,3,2,u,a)
  call set_row(3,v,3,3,a)
  call set_row(1,v,3,0,a)
  call scale_matrix(3,3,-2d0,a)
  call scale_matrix(3,0,17d0,a)
  write(*,'(3g14.6)') a
  write(*,'(5g14.6)') u
  write(*,'(5g14.6)') v
end program
"""
with tempfile.TemporaryDirectory() as tmp:
    def run(*cmd):
        return subprocess.run(cmd,cwd=tmp,text=True,capture_output=True,timeout=60)
    path=Path(tmp,"update.f90")
    path.write_text(source)
    g=run(args.gnu,"-std=f2018","-fcheck=all",path,"-o","reference")
    assert g.returncode==0,g
    g,f=run("./reference"),run(args.candidate,path)
    assert g.returncode==f.returncode==0 and g.stdout==f.stdout,(g,f)
    assert list(map(float,f.stdout.split()))==[182,-8,-18,182,-4,16,182,6,-14,-91,-91,-91,4,2,-3,700,701,9,-8,7,800,801]
    for old,new in [
        ("copy_row(3,3,2,u,a)", "copy_row(3,3,2,u,(a))"),
        ("  a(i,1:n)=u(1:n)", "  u(1)=0d0\n  a(i,1:n)=u(1:n)"),
        ("  a(i,1:n)=u(1:n)", "  a(i,1:n)=u(1:n-1)"),
        ("  a(1:m,1:n)=a(1:m,1:n)*s", "  s=0d0\n  a(1:m,1:n)=a(1:m,1:n)*s"),
    ]:
        path.write_text(source.replace(old,new,1))
        f=run(args.candidate,"--check",path)
        assert f.returncode!=0 and not f.stdout,(old,new,f)
    path.write_text(source.replace("copy_row(3,3,2,u,a)","copy_row(3,3,4,u,a)"))
    f=run(args.candidate,path)
    assert f.returncode!=0 and not f.stdout and "Backtrace" not in f.stderr,f
