"""Compare explicit matrix filling with a read-only external INTEGER helper."""
import argparse
from pathlib import Path
import subprocess
import tempfile

parser=argparse.ArgumentParser()
parser.add_argument("--candidate",required=True)
parser.add_argument("--gnu",required=True)
args=parser.parse_args()
source="""integer function digits(n)
  implicit none
  integer :: n,k
  k=10
  digits=1
  do while(k<=n)
    k=k*10
    digits=digits+1
  end do
end function
subroutine labels(m,n,a)
  implicit none
  integer :: m,n,i,j,scale,digits
  real(8) :: a(m,n)
  scale=10**digits(n)
  do j=1,n
    do i=1,m
      a(i,j)=real(scale*i+j,kind=8)
    end do
  end do
end subroutine
program main
  implicit none
  real(8) :: a(2,13)
  a=-99d0
  call labels(2,12,a)
  write(*,'(2g14.6)') a
  call labels(2,3,a)
  call labels(2,0,a)
  call labels(0,3,a)
  write(*,'(2g14.6)') a(:,1:4)
end program
""".replace('digits','column_digits')
with tempfile.TemporaryDirectory() as tmp:
    def run(*cmd):
        return subprocess.run(cmd,cwd=tmp,text=True,capture_output=True,timeout=60)
    path=Path(tmp,"labels.f90")
    path.write_text(source)
    build=run(args.gnu,"-std=f2018","-fcheck=all",path,"-o","reference")
    assert build.returncode == 0,build
    ref,ff=run("./reference"),run(args.candidate,path)
    assert ref.returncode == ff.returncode == 0 and ref.stdout == ff.stdout,(ref,ff)
    out=list(map(float,ff.stdout.split()))
    assert out[:24] == [x+j for j in range(1,13) for x in (100,200)]
    assert out[24:] == [-99,-99,11,21,12,22,13,23,104,204]
    for old,new in [
        ("  k=10","  n=7\n  k=10"),
        ("  k=10","  write(*,*) n\n  k=10"),
        ("  scale=10","  m=2\n  scale=10"),
        ("column_digits(n)\n  do j","column_digits(m)\n  do j"),
        ("call labels(2,12,a)","call labels(2,12,(a))"),
    ]:
        path.write_text(source.replace(old,new,1))
        ff=run(args.candidate,"--check",path)
        assert ff.returncode != 0 and not ff.stdout, (old,new,ff)
