"""A direct scalar result store relays each iteration's seed back."""
import argparse
from pathlib import Path
import subprocess
import tempfile

parser = argparse.ArgumentParser()
parser.add_argument("--candidate", required=True)
parser.add_argument("--gnu", required=True)
args = parser.parse_args()
source = """real(8) function advance(lo,hi,state)
  implicit none
  real(8) :: lo,hi
  integer :: state
  state=2*state+3
  if (state>=101) state=state-101
  advance=lo+(hi-lo)*real(state,kind=8)/101d0
end function
subroutine fill(lo,hi,state,a)
  implicit none
  integer,parameter :: n=3
  real(8) :: lo,hi,advance,a(n)
  integer :: state,i
  do i=1,n
    a(i)=advance(lo,hi,state)
  end do
end subroutine
program verify
  implicit none
  integer :: state
  real(8) :: a(3)
  state=17
  call fill(1d0,3d0,state,a)
  print *,state,a
  call fill(1d0,3d0,state,a)
  print *,state,a
end program
"""

with tempfile.TemporaryDirectory() as tmp:
    def run(*cmd):
        return subprocess.run(cmd, cwd=tmp, text=True, capture_output=True, timeout=45)

    fixture = Path(tmp, "relay.f90")
    fixture.write_text(source)
    build = run(args.gnu, "-std=f2018", "-fcheck=all", fixture, "-o", "reference")
    assert build.returncode == 0, build
    for cmd in [("./reference",), (args.candidate, fixture)]:
        result = run(*cmd)
        assert result.returncode == 0, result
        output = list(map(float, result.stdout.split()))
        assert len(output) == 8, result
        state = 17
        for pos in (0, 4):
            expected = []
            for _ in range(3):
                state = (2*state+3) % 101
                expected.append(1+2*state/101)
            assert output[pos] == state, result
            assert all(abs(x-y) < 1e-13 for x,y in zip(output[pos+1:pos+4],expected)), result

    for replaced in ["a(i)=advance(lo,hi,state+1)", "a(i)=1d0+advance(lo,hi,state)",
                     "a(i)=advance(lo,hi,(state))"]:
        fixture.write_text(source.replace("a(i)=advance(lo,hi,state)",replaced))
        result = run(args.candidate, "--check", fixture)
        assert result.returncode != 0 and not result.stdout, result

    fixture.write_text(source.replace("call fill(1d0,3d0,state,a)", "call fill(1d0,3d0,state+1,a)"))
    result = run(args.candidate, "--check", fixture)
    assert result.returncode != 0 and not result.stdout, result
