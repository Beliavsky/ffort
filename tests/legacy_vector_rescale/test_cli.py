"""Check legacy in-place vector sections with readonly bounds and reductions."""
import argparse
from pathlib import Path
import subprocess
import tempfile

p=argparse.ArgumentParser()
p.add_argument("--candidate",required=True)
p.add_argument("--gnu",required=True)
args=p.parse_args()
s="""subroutine scale(n,a,bot,top)
  implicit none
  integer :: n
  real(8) :: a(n),bot,top,lo,hi,low,high
  lo=min(bot,top)
  hi=max(bot,top)
  if (lo==hi) then
    a(1:n)=lo
    return
  end if
  low=minval(a(1:n))
  high=maxval(a(1:n))
  if (low==high) then
    a(1:n)=(lo+hi)/2d0
  else
    a(1:n)=lo+(a(1:n)-low)*(hi-lo)/(high-low)
  end if
end subroutine
program main
  implicit none
  real(8) :: a(5),lo,hi
  a=[1d0,2d0,4d0,40d0,41d0]
  lo=4d0
  hi=10d0
  call scale(3,a,hi,lo)
  write(*,'(5f10.2)') a
  a(1:3)=1d0
  call scale(3,a,lo,hi)
  write(*,'(5f10.2)') a
  call scale(0,a,lo,hi)
  write(*,'(5f10.2)') a
  call scale(3,a,lo,lo)
  write(*,'(5f10.2)') a
  write(*,'(2f10.2)') lo,hi
end program
"""
with tempfile.TemporaryDirectory() as tmp:
    def run(*a):
        return subprocess.run(a,cwd=tmp,text=True,capture_output=True,timeout=60)
    path=Path(tmp,"test.f90")
    path.write_text(s)
    g=run(args.gnu,"-std=f2018","-fcheck=all",path,"-o","gnu")
    assert g.returncode==0,g
    g,f=run("./gnu"),run(args.candidate,path)
    assert g.returncode==f.returncode==0 and g.stdout==f.stdout,(g,f)
    assert list(map(float,f.stdout.split()))==[4,6,10,40,41]+[7,7,7,40,41]*2+[4,4,4,40,41,4,10],f
    for old,new in (
        ("call scale(3,a,hi,lo)","call scale(3,a+1d0,hi,lo)"),
        ("call scale(3,a,hi,lo)","call scale(3,a,a(1),lo)"),
        ("lo=min(bot,top)","bot=0d0\n  lo=min(bot,top)"),
        ("lo=min(bot,top)","n=1\n  lo=min(bot,top)"),
    ):
        path.write_text(s.replace(old,new,1))
        f=run(args.candidate,"--check",path)
        assert f.returncode!=0,(old,new,f)
