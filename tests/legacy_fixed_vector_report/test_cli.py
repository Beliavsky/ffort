"""Fixed-vector formatted reports have two read-only arguments."""
import argparse
from pathlib import Path
import subprocess
import tempfile

parser = argparse.ArgumentParser()
parser.add_argument("--candidate", required=True)
parser.add_argument("--gnu", required=True)
args = parser.parse_args()
source = """subroutine report(a,title)
  implicit none
  integer,parameter :: n=3
  real(8) :: a(n)
  character(*) :: title
  if (len_trim(title)>0) then
    write(*,'(a,1x,3g14.6)') trim(title),a(3),a(1),a(2)
  else
    write(*,'(3g14.6)') a(3),a(1),a(2)
  end if
end subroutine
program main
  implicit none
  real(8) :: a(3)
  character(10) :: title
  a=[1.25d0,-7.5d0,2d0]
  title='Point'
  call report(a,title)
  call report(a,' ')
  write(*,'(a,1x,3g14.6)') title,a(1),a(2),a(3)
end program
"""

with tempfile.TemporaryDirectory() as tmp:
    def run(*cmd):
        return subprocess.run(cmd, cwd=tmp, text=True, capture_output=True, timeout=45)

    fixture = Path(tmp, "report.f90")
    fixture.write_text(source)
    build = run(args.gnu, "-std=f2018", "-fcheck=all", fixture, "-o", "reference")
    assert build.returncode == 0, build
    reference = run("./reference")
    candidate = run(args.candidate, fixture)
    assert reference.returncode == candidate.returncode == 0, (reference, candidate)
    assert candidate.stdout == reference.stdout, (reference, candidate)
    for statement in ["a(2)=42d0", "title='changed'", "read(*,*) a(1)", "call escape(a)"]:
        mutated = source.replace("  if (len_trim", f"  {statement}\n  if (len_trim")
        fixture.write_text(mutated + """
subroutine escape(x)
  real(8), intent(out) :: x(3)
  x=42d0
end subroutine
""")
        result = run(args.candidate, "--check", fixture)
        assert result.returncode != 0 and not result.stdout, result
