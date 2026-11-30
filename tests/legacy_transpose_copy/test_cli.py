"""Check whole-matrix TRANSPOSE at two independent explicit extents."""
import argparse
from pathlib import Path
import subprocess
import tempfile

parser=argparse.ArgumentParser()
parser.add_argument("--candidate",required=True)
parser.add_argument("--gnu",required=True)
args=parser.parse_args()
source="""subroutine transpose_copy(m,n,a,b)
  implicit none
  integer :: m,n
  real(8) :: a(m,n), b(n,m)
  b=transpose(a)
end subroutine
program main
  implicit none
  real(8) :: a(2,4),b(3,3)
  a=reshape([1d0,2d0,3d0,4d0,5d0,6d0,41d0,42d0],[2,4])
  b=43d0
  call transpose_copy(2,3,a,b)
  write(*,'(3f8.2)') b
  write(*,'(2f8.2)') a
  call transpose_copy(0,3,a,b)
  call transpose_copy(2,0,a,b)
  write(*,'(3f8.2)') b
end program
"""
with tempfile.TemporaryDirectory() as tmp:
    def run(*cmd):
        return subprocess.run(cmd,cwd=tmp,text=True,capture_output=True,timeout=60)
    path=Path(tmp,"transpose_copy.f90")
    path.write_text(source)
    g=run(args.gnu,"-std=f2018","-fcheck=all",path,"-o","reference")
    assert g.returncode==0,g
    g,f=run("./reference"),run(args.candidate,path)
    assert g.returncode==f.returncode==0 and g.stdout==f.stdout,(g,f)
    b=[1,3,5,2,4,6,43,43,43]
    assert list(map(float,f.stdout.split()))==b+[1,2,3,4,5,6,41,42]+b,f
    for old,new in [
        ("call transpose_copy(2,3,a,b)","call transpose_copy(2,3,a,a)"),
        ("call transpose_copy(2,3,a,b)","call transpose_copy(2,3,a,b+1d0)"),
        ("b(n,m)","b(m,n)"),
        ("  b=transpose(a)","  a(1,1)=0d0\n  b=transpose(a)"),
    ]:
        path.write_text(source.replace(old,new,1))
        f=run(args.candidate,path)
        assert f.returncode!=0 and not f.stdout,(old,new,f)
