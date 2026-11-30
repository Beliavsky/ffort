"""Check mixed-rank writable explicit dummies and a private pivot vector."""
import argparse
from pathlib import Path
import subprocess
import tempfile

parser=argparse.ArgumentParser()
parser.add_argument("--candidate",required=True)
parser.add_argument("--gnu",required=True)
args=parser.parse_args()
source="""subroutine reduce_square(n,a,b,x,info)
  implicit none
  integer :: n, info, i, j
  integer :: p(n)
  real(8) :: a(n,n), b(n), x(n), t
  info=0
  p(1:n)=0
  x(1:n)=0d0
  do i=n,1,-1
    t=abs(a(i,i))
    if (t==0d0) then
      info=1
      if (b(i)/=0d0) info=2
      write(*,'(a,i8)') 'Missing pivot: ',i
    else
      p(i)=i
      a(i,i:n)=a(i,i:n)/t
      b(p(i))=b(p(i))/t
      x(i)=b(p(i))
      do j=1,n
        if (j/=i) a(j,i:n)=a(j,i:n)-a(j,i)*a(i,i:n)
      end do
    end if
  end do
end subroutine
program main
  implicit none
  integer :: info
  real(8) :: a(3,4), b(4), x(4)
  a=0d0
  a(1,1)=2d0
  a(:,4)=41d0
  b=[6d0,0d0,5d0,42d0]
  x=43d0
  call reduce_square(3,a,b,x,info)
  write(*,'(i4,4g14.6)') info,x
  write(*,'(4g14.6)') b
  write(*,'(3g14.6)') a(:,4)
  a(1,1)=2d0
  b=[6d0,5d0,0d0,42d0]
  call reduce_square(3,a,b,x,info)
  write(*,'(i4,4g14.6)') info,x
  call reduce_square(0,a,b,x,info)
  write(*,'(i4,4g14.6)') info,x
end program
"""
with tempfile.TemporaryDirectory() as tmp:
    def run(*cmd):
        return subprocess.run(cmd,cwd=tmp,text=True,capture_output=True,timeout=60)
    path=Path(tmp,"reduce_square.f90")
    path.write_text(source)
    g=run(args.gnu,"-std=f2018","-fcheck=all",path,"-o","reference")
    assert g.returncode==0,g
    g,f=run("./reference"),run(args.candidate,path)
    assert g.returncode==f.returncode==0 and g.stdout==f.stdout,(g,f)
    out=f.stdout.splitlines()
    assert [int(out[i].split()[0]) for i in (2,7,8)]==[1,2,0],out
    assert list(map(float,out[3].split()))==[3,0,5,42],out
    assert list(map(float,out[4].split()))==[41]*3,out
    for old,new in [
        ("call reduce_square(3,a,b,x,info)", "call reduce_square(3,a,b,b,info)"),
        ("call reduce_square(3,a,b,x,info)", "call reduce_square(3,a,b,x+1d0,info)"),
        ("call reduce_square(3,a,b,x,info)", "call reduce_square(3,a,b,x,(info))"),
        ("call reduce_square(3,a,b,x,info)", "call reduce_square(info,a,b,x,info)"),
        ("  info=0", "  n=1\n  info=0"),
        ("p(1:n)=0", "p(1:n)=1+int(sum(a(1:n,1:n)))"),
    ]:
        path.write_text(source.replace(old,new,1))
        f=run(args.candidate,"--check",path)
        assert f.returncode!=0 and not f.stdout,(old,new,f)
    path.write_text(source.replace("t=abs(a(i,i))","t=abs(a(4,i))"))
    f=run(args.candidate,path)
    assert f.returncode!=0 and not f.stdout and "bound" in f.stderr.lower(),f
