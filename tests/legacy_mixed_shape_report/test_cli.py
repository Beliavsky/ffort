"""Formatted row output for a read-only REAL(8) dummy with mixed extents."""
import argparse
from pathlib import Path
import subprocess
import tempfile

parser = argparse.ArgumentParser()
parser.add_argument("--candidate", required=True)
parser.add_argument("--gnu", required=True)
args = parser.parse_args()
source = """subroutine report(n,a,limit,title)
  implicit none
  integer :: n
  real(8) :: a(n,3)
  integer :: limit
  character(*) :: title
  integer :: i
  if (n<=0.or.limit<=0) return
  write(*,'(a)') trim(title)
  do i=1,min(n,limit)
    write(*,'(i2,3g14.6,a)') i,a(i,1:3),' :'
  end do
end subroutine
program main
  implicit none
  real(8) :: a(2,3)
  a(:,1)=[1d0,2d0]
  a(:,2)=[-1d0,-2d0]
  a(:,3)=[0.25d0,0.5d0]
  call report(2,a,2,'Full')
  call report(2,a,1,'Short')
  call report(2,a,0,'Skip')
  write(*,'(3g14.6)') a
end program
"""

with tempfile.TemporaryDirectory() as tmp:
    def run(*cmd):
        return subprocess.run(cmd, cwd=tmp, text=True, capture_output=True, timeout=45)

    fixture = Path(tmp, "row.f90")
    fixture.write_text(source)
    build = run(args.gnu, "-std=f2018", "-fcheck=all", fixture, "-o", "reference")
    assert build.returncode == 0, build
    gnu = run("./reference")
    ff = run(args.candidate, fixture)
    assert gnu.returncode == ff.returncode == 0 and gnu.stdout == ff.stdout, (gnu,ff)
    for statement in ["a(1,2)=99d0", "limit=1", "n=1", "title='changed'", "read(*,*) a(1,1)"]:
        fixture.write_text(source.replace("  if (n<=0", f"  {statement}\n  if (n<=0"))
        ff = run(args.candidate, "--check", fixture)
        assert ff.returncode != 0 and not ff.stdout, ff

# Cover a literal fixed-first extent with a limit and a named fixed-first
# extent with only a title. Exercise the nested descriptor group too.
transpose = source.replace("a(n,3)", "a(3,n)").replace(
    "i,a(i,1:3)", "i,a(1:3,i)"
).replace("a(2,3)", "a(3,2)").replace(
    "  a(:,1)=[1d0,2d0]\n  a(:,2)=[-1d0,-2d0]\n  a(:,3)=[0.25d0,0.5d0]",
    "  a(:,1)=[1d0,-1d0,0.25d0]\n  a(:,2)=[2d0,-2d0,0.5d0]"
)
named = transpose.replace("  real(8) :: a(3,n)", "  integer,parameter :: k=3\n  real(8) :: a(k,n)").replace(
    "(n,a,limit,title)", "(n,a,title)"
).replace("  integer :: limit\n", "").replace(
    "n<=0.or.limit<=0", "n<=0"
).replace("min(n,limit)", "n").replace(
    "'(i2,3g14.6,a)') i,a(1:3,i),' :'", "'(i2,(5g14.6))') i,a(1:k,i)"
).replace("report(2,a,2,", "report(2,a,").replace(
    "report(2,a,1,", "report(1,a,"
).replace("report(2,a,0,", "report(0,a,")
for code in (transpose,named):
    with tempfile.TemporaryDirectory() as tmp:
        fixture=Path(tmp,"col.f90")
        fixture.write_text(code)
        build=run(args.gnu,"-std=f2018","-fcheck=all",fixture,"-o","reference")
        assert build.returncode == 0, build
        gnu=run("./reference")
        ff=run(args.candidate,fixture)
        assert gnu.returncode == ff.returncode == 0 and gnu.stdout == ff.stdout, (gnu,ff)
        fixture.write_text(code.replace("  if (n<=0","  a(1,1)=99d0\n  if (n<=0"))
        ff=run(args.candidate,"--check",fixture)
        assert ff.returncode != 0 and not ff.stdout, ff
