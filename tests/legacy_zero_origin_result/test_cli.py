"""Check bounded zero-origin external output remapping and section stores."""
import argparse
import subprocess
import tempfile
from pathlib import Path

parser=argparse.ArgumentParser()
parser.add_argument("--candidate", required=True)
parser.add_argument("--gnu", required=True)
args=parser.parse_args()
source="""subroutine prefix(n,x,y)
  implicit none
  integer :: n,i
  real(8) :: x(n),y(0:n)
  y(0)=0d0
  do i=1,n
    y(i)=y(i-1)+x(i)
  end do
end subroutine
subroutine rescale(n,h,w)
  implicit none
  integer :: n,i
  real(8) :: h,w(0:n)
  if (h<=0d0) then
    write(*,'(a,g14.6)') 'Invalid h:',h
    stop 1
  end if
  do i=0,n
    w(i)=i+1d0
  end do
  w(0:n)=w(0:n)/h
end subroutine
program verify
  implicit none
  real(8) :: x(4),y(-2:3),w(5)
  x=[1d0,2d0,4d0,41d0]
  y=42d0
  w=43d0
  call prefix(3,x,y)
  print '(6f8.2)', y
  call prefix(0,x,y)
  print '(6f8.2)', y
  call rescale(3,2d0,w)
  print '(5f8.2)', w
  call rescale(0,4d0,w)
  print '(5f8.2)', w
  print '(4f8.2)', x
end program
"""
with tempfile.TemporaryDirectory() as tmp:
    def run(*argv):
        return subprocess.run(argv,cwd=tmp,capture_output=True,text=True,timeout=60)
    path=Path(tmp,"zero_based.f90")
    for variant,expected in [(source,0),(source.replace("rescale(3,2d0,w)", "rescale(3,0d0,w)"),1)]:
        path.write_text(variant)
        g=run(args.gnu,"-std=f2018","-fcheck=all",path,"-o","gnu")
        assert g.returncode==0,g
        g,f=run("./gnu"),run(args.candidate,path)
        assert g.returncode==f.returncode==expected and g.stdout==f.stdout,(g,f)
        if expected==0:
            assert [float(i) for i in f.stdout.split()]==[0,1,3,7,42,42]*2+[.5,1,1.5,2,43,.25,1,1.5,2,43,1,2,4,41],f
    for old,new in [
        ("call prefix(3,x,y)","call prefix(3,x,x)"),
        ("call prefix(3,x,y)","call prefix(3,x,(y))"),
        ("  y(0)=0d0","  x(1)=0d0\n  y(0)=0d0"),
        ("  w(0:n)=w(0:n)/h","  h=0d0\n  w(0:n)=w(0:n)/h"),
    ]:
        path.write_text(source.replace(old,new,1))
        f=run(args.candidate,"--check",path)
        assert f.returncode!=0,(old,new,f)
