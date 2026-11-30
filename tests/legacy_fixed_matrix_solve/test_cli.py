"""Check a fixed explicit matrix and a separate scalar/vector output pair."""
import argparse
from pathlib import Path
import subprocess
import tempfile

parser=argparse.ArgumentParser()
parser.add_argument("--candidate",required=True)
parser.add_argument("--gnu",required=True)
args=parser.parse_args()
source="""subroutine solve_small(a,b,d,x)
  implicit none
  real(8) :: a(2,2), b(2), d, x(2)
  d=a(1,1)*a(2,2)-a(1,2)*a(2,1)
  if (d==0d0) then
    x(1:2)=0d0
    return
  end if
  x(1)=(a(2,2)*b(1)-a(1,2)*b(2))/d
  x(2)=(-a(2,1)*b(1)+a(1,1)*b(2))/d
end subroutine
program main
  implicit none
  real(8) :: a(2,2),b(3),x(3),d
  a=reshape([2d0,1d0,1d0,3d0],[2,2])
  b=[5d0,7d0,11d0]
  x(3)=19d0
  call solve_small(a,b,d,x)
  write(*,'(4g14.6)') d,x
  a(:,2)=a(:,1)
  call solve_small(a,b,d,x)
  write(*,'(4g14.6)') d,x
  write(*,'(3g14.6)') b
end program
"""
with tempfile.TemporaryDirectory() as tmp:
    def run(*cmd):
        return subprocess.run(cmd,cwd=tmp,text=True,capture_output=True,timeout=60)
    path=Path(tmp,"solve_small.f90")
    path.write_text(source)
    g=run(args.gnu,"-std=f2018","-fcheck=all",path,"-o","reference")
    assert g.returncode==0,g
    g,f=run("./reference"),run(args.candidate,path)
    assert g.returncode==f.returncode==0 and g.stdout==f.stdout,(g,f)
    assert list(map(float,f.stdout.split()))==[5,1.6,1.8,19,0,0,0,19,5,7,11]
    for old,new in [
        ("call solve_small(a,b,d,x)", "call solve_small(a,b,d,b)"),
        ("call solve_small(a,b,d,x)", "call solve_small(a,b,a(1,1),x)"),
        ("call solve_small(a,b,d,x)", "call solve_small(a,b,(d),x)"),
        ("  d=a(1,1)", "  a(1,1)=0d0\n  d=a(1,1)"),
        ("-a(2,1)*b(1)", "-a(3,1)*b(1)"),
    ]:
        path.write_text(source.replace(old,new,1))
        f=run(args.candidate,"--check",path)
        assert f.returncode!=0 and not f.stdout,(old,new,f)
