"""Verify negatively strided rank-two destinations with omitted INTENT."""
import argparse
from pathlib import Path
import subprocess
import tempfile

p = argparse.ArgumentParser()
p.add_argument("--candidate", required=True)
p.add_argument("--gnu", required=True)
args = p.parse_args()
heads = """subroutine {name}(m,n,a,b)
  implicit none
  integer :: m,n
  real(8) :: a(m,n),b(m,n)
  b({dst})=a(1:m,1:n)
end subroutine
"""
source = "".join(heads.format(name=k,dst=d) for k,d in [
    ("columns","1:m,n:1:-1"), ("rows","m:1:-1,1:n"), ("both","m:1:-1,n:1:-1"),
])+"""program main
  implicit none
  real(8) :: a(2,3),b(2,4)
  a=reshape([1d0,11d0,2d0,12d0,3d0,13d0],[2,3])
  b=-99d0
  call columns(2,3,a,b)
  write(*,'(2g14.6)') b
  call rows(2,3,a,b)
  write(*,'(2g14.6)') b
  call both(2,3,a,b)
  call both(2,0,a,b)
  call both(0,3,a,b)
  write(*,'(2g14.6)') b
  write(*,'(2g14.6)') a
end program
"""
with tempfile.TemporaryDirectory() as tmp:
    def run(*cmd):
        return subprocess.run(cmd,cwd=tmp,text=True,capture_output=True,timeout=60)
    path=Path(tmp,"reverse.f90")
    path.write_text(source)
    build=run(args.gnu,"-std=f2018","-fcheck=all",path,"-o","reference")
    assert build.returncode == 0, build
    ref,ff=run("./reference"),run(args.candidate,path)
    assert ref.returncode == ff.returncode == 0 and ref.stdout == ff.stdout, (ref,ff)
    assert list(map(float,ff.stdout.split())) == [
        3,13,2,12,1,11,-99,-99, 11,1,12,2,13,3,-99,-99,
        13,3,12,2,11,1,-99,-99, 1,11,2,12,3,13,
    ]
    for old,new in [
        ("n:1:-1","n:1:-2"), ("n:1:-1","n:2:-1"),
        ("call columns(2,3,a,b)","call columns(2,3,a,a)"),
        ("call columns(2,3,a,b)","call columns(2,3,a,(b))"),
        ("  b(1:m,n","  n=1\n  b(1:m,n"),
    ]:
        path.write_text(source.replace(old,new,1))
        ff=run(args.candidate,"--check",path)
        assert ff.returncode != 0 and not ff.stdout, (old,new,ff)
