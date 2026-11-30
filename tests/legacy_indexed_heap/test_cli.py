"""Check independent extents for the indexed heap's two backing arrays."""
import argparse
from pathlib import Path
import subprocess
import tempfile

p = argparse.ArgumentParser()
p.add_argument("--candidate", required=True)
p.add_argument("--gnu", required=True)
args = p.parse_args()
fixture = Path(__file__).with_name("heap.f90").read_text()


def run(*cmd):
    return subprocess.run(cmd, text=True, capture_output=True, timeout=45)


with tempfile.TemporaryDirectory() as tmp:
    source = Path(tmp) / "heap.f90"
    exe = Path(tmp) / "reference"
    source.write_text(fixture)
    ref = run(args.gnu, "-std=f2018", "-fcheck=all", str(source), "-o", str(exe))
    assert ref.returncode == 0, ref
    ref, act = run(str(exe)), run(args.candidate, str(source))
    assert ref.returncode == act.returncode == 0, (ref, act)
    assert list(map(int, ref.stdout.split())) == list(map(int, act.stdout.split()))
    for old, new in (
        ("promote_maximum(n,a,idx)", "promote_maximum(n,a,(idx))"),
        ("promote_maximum(n,a,idx)", "promote_maximum(n+5,a,idx)"),
        ("    do i=2,n", "    a(1)=0d0\n    do i=2,n"),
        ("idx=[4,1,5,2,-99]", "idx=[4,1,7,2,-99]"),
        ("take_maximum(n,a,idx,item)", "take_maximum(n,a,idx,idx(1))"),
    ):
        source.write_text(fixture.replace(old,new,1))
        act = run(args.candidate, str(source))
        assert act.returncode != 0 and not act.stdout, (old, new, act)

# The matrix path compares scalar cells and takes read-only column snapshots.
columns = """subroutine order_columns(n,a,idx)
  implicit none
  integer :: n
  integer,parameter :: width=3
  real(8) :: a(width,n),best(width)
  integer :: idx(n),i,j,slot,key
  do i=1,n
    idx(i)=i
  end do
  do i=1,n-1
    slot=i
    key=idx(i)
    best(1:width)=a(1:width,key)
    do j=i+1,n
      key=idx(j)
      if (a(1,key)<best(1).or.(a(1,key)==best(1).and.a(2,key)<best(2))) then
        slot=j
        best(1:width)=a(1:width,key)
      end if
    end do
    key=idx(slot)
    idx(slot)=idx(i)
    idx(i)=key
  end do
end subroutine
program verify
  implicit none
  real(8) :: a(3,5)
  integer :: idx(6)
  a(1,:)=[2d0,-1d0,2d0,0d0,-1d0]
  a(2,:)=[1d0,5d0,-3d0,0d0,2d0]
  a(3,:)=[11d0,22d0,33d0,44d0,55d0]
  idx=99
  call order_columns(0,a,idx)
  write(*,'(6i4)') idx
  call order_columns(5,a,idx)
  write(*,'(6i4)') idx
  write(*,'(5g14.6)') a
end program
"""
with tempfile.TemporaryDirectory() as tmp:
    src=Path(tmp,"columns.f90")
    ref=Path(tmp,"reference")
    src.write_text(columns)
    comp=subprocess.run([args.gnu,"-std=f2018","-fcheck=all",src,"-o",ref],capture_output=True,text=True,timeout=45)
    assert comp.returncode == 0, comp
    g=subprocess.run([ref],capture_output=True,text=True,timeout=45)
    f=subprocess.run([args.candidate,src],capture_output=True,text=True,timeout=45)
    assert g.returncode == f.returncode == 0 and g.stdout == f.stdout, (g,f)
    assert list(map(int,f.stdout.split()[:12])) == [99]*6+[5,2,4,3,1,99], f
    for old,new in [
        ("best(1:width)=a(1:width,key)", "a(1:width,key)=best(1:width)"),
        ("call order_columns(5,a,idx)", "call order_columns(5,a,(idx))"),
    ]:
        src.write_text(columns.replace(old,new))
        f=subprocess.run([args.candidate,"--check",src],capture_output=True,text=True,timeout=45)
        assert f.returncode != 0 and not f.stdout, (old,new,f)
