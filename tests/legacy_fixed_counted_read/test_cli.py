"""A counted loop may inspect fixed arrays without making them writable."""
import argparse
from pathlib import Path
import subprocess
import tempfile

parser = argparse.ArgumentParser()
parser.add_argument("--candidate", required=True)
parser.add_argument("--gnu", required=True)
args = parser.parse_args()
source = """logical function at_least(a,b) result(ok)
  implicit none
  real(8) :: a(4), b(4)
  integer :: i
  ok=.true.
  do i=4,1,-1
    if (a(i)==b(i)) cycle
    ok=a(i)>b(i)
    exit
  end do
end function
program verify
  implicit none
  logical, external :: at_least
  real(8) :: a(4),b(4),c(4)
  a=[1d0,8d0,9d0,10d0]
  b=[2d0,8d0,9d0,10d0]
  c=[1d0,8d0,9d0,9d0]
  print *,at_least(a,a),at_least(a,b),at_least(a,c),at_least(b,a)
  print *,a,b,c
end program
"""
with tempfile.TemporaryDirectory() as tmp:
    def run(*cmd):
        return subprocess.run(cmd, cwd=tmp, text=True, capture_output=True, timeout=45)

    fixture = Path(tmp, "loop.f90")
    fixture.write_text(source)
    build = run(args.gnu, "-std=f2018", "-fcheck=all", fixture, "-o", "reference")
    assert build.returncode == 0, build
    for cmd in [("./reference",), (args.candidate, fixture)]:
        result = run(*cmd)
        assert result.returncode == 0, result
        values = result.stdout.split()
        assert values[:4] == ["T", "F", "T", "T"], result
        assert list(map(float, values[4:])) == [1,8,9,10,2,8,9,10,1,8,9,9], result

    for inserted in ["a(i)=123d0", "call overwrite(a)"]:
        fixture.write_text(source.replace("    exit", f"    {inserted}\n    exit") + """
subroutine overwrite(x)
  real(8), intent(out) :: x(4)
  x=123d0
end subroutine
""")
        result = run(args.candidate, fixture)
        assert result.returncode != 0 and not result.stdout, result
