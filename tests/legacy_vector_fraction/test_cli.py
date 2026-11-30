"""Read-only vector conversion chain with separately owned result."""
import argparse
from pathlib import Path
import subprocess
import tempfile
p=argparse.ArgumentParser()
p.add_argument("--candidate",required=True)
p.add_argument("--gnu",required=True)
args=p.parse_args()
s="""subroutine fractional(n,x,y)
  implicit none
  integer :: n
  real(8) :: x(n),y(n)
  y(1:n)=abs(x(1:n))-real(int(abs(x(1:n))),kind=8)
end subroutine
program verify
  implicit none
  real(8) :: x(6),y(6)
  x=[-2.25d0,0d0,1.875d0,-4d0,5.625d0,41d0]
  y=42d0
  call fractional(5,x,y)
  call fractional(0,x,y)
  print '(6f9.3)', x,y
end program
"""
with tempfile.TemporaryDirectory() as td:
  def run(*argv):
    return subprocess.run(argv,cwd=td,capture_output=True,text=True,timeout=60)
  path=Path(td,"test.f90")
  path.write_text(s)
  g=run(args.gnu,"-std=f2018","-fcheck=all",path,"-o","gnu")
  assert g.returncode==0,g
  g,f=run("./gnu"),run(args.candidate,path)
  assert g.returncode==f.returncode==0 and g.stdout==f.stdout,(g,f)
  assert list(map(float,f.stdout.split()))==[-2.25,0,1.875,-4,5.625,41,.25,0,.875,0,.625,42],f
  for old,new in [
    ("fractional(5,x,y)","fractional(5,x,x)"),
    ("fractional(5,x,y)","fractional(5,x,(y))"),
    ("  y(1:n)=","  x(1)=0d0\n  y(1:n)="),
  ]:
    path.write_text(s.replace(old,new,1))
    f=run(args.candidate,"--check",path)
    assert f.returncode!=0,(old,new,f)
