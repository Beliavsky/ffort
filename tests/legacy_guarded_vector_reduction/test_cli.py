"""Verify a read-only reduction with guards and a separate scalar helper."""
import argparse
from pathlib import Path
import subprocess
import tempfile

parser = argparse.ArgumentParser()
parser.add_argument("--candidate", required=True)
parser.add_argument("--gnu", required=True)
args = parser.parse_args()
source = """function local_logarithm(x) result(y)
  implicit none
  real(8) :: x,y
  y=log(x)/log(2d0)
end function
function weight_entropy(n,x) result(y)
  implicit none
  integer :: n,i
  real(8) :: x(n),y,total,z,local_logarithm
  if (any(x(1:n)<0d0)) then
    write(*,'(a)') 'negative entry'
    stop 1
  end if
  total=sum(x(1:n))
  if (total==0d0) then
    write(*,'(a)') 'empty or zero'
    stop 1
  end if
  y=0d0
  do i=1,n
    if (x(i)>0d0) then
      z=x(i)/total
      y=y-local_logarithm(z)*z
    end if
  end do
end function
program main
  implicit none
  real(8), external :: weight_entropy
  real(8) :: x(5),r
  x=[1d0,0d0,1d0,2d0,41d0]
  r=weight_entropy(4,x)
  write(*,'(f8.3,5f8.2)') r,x
end program
"""
with tempfile.TemporaryDirectory() as tmp:
    def cmd(*argv):
        return subprocess.run(argv,cwd=tmp,text=True,capture_output=True,timeout=60)
    p=Path(tmp,"weight.f90")
    for old,new,code in [
        ("","","0"),
        ("1d0,0d0,1d0,2d0","1d0,-1d0,1d0,2d0","1"),
        ("1d0,0d0,1d0,2d0","0d0,0d0,0d0,0d0","1"),
        ("weight_entropy(4,x)","weight_entropy(0,x)","1"),
    ]:
        p.write_text(source.replace(old,new,1) if old else source)
        g=cmd(args.gnu,"-std=f2018","-fcheck=all",p,"-o","gnu")
        assert g.returncode==0,g
        g,f=cmd("./gnu"),cmd(args.candidate,p)
        assert g.returncode==f.returncode==int(code) and g.stdout==f.stdout,(old,g,f)
        if code=="0":
            assert list(map(float,f.stdout.split()))==[1.5,1,0,1,2,41],f
    for old,new in (
        ("  total=sum","  x(1)=0d0\n  total=sum"),
        ("  total=sum","  n=1\n  total=sum"),
        ("  y=log(x)","  x=1d0\n  y=log(x)"),
    ):
        p.write_text(source.replace(old,new,1))
        f=cmd(args.candidate,"--check",p)
        assert f.returncode!=0,(old,new,f)
