"""Unrestricted ISO_FORTRAN_ENV USE in main and module scopes."""
import argparse
from pathlib import Path
import subprocess
import tempfile

p = argparse.ArgumentParser()
p.add_argument("--candidate", required=True)
p.add_argument("--gnu", required=True)
args = p.parse_args()

source = """module settings
  use iso_fortran_env
  implicit none
  private
  integer, parameter, public :: wp = real64
end module
program example
  use settings, only: wp
  use, intrinsic :: iso_fortran_env
  implicit none
  real(wp) :: x
  integer(int64) :: n
  x = 3.125_real64
  n = 2_int64**45
  write(output_unit, '(f7.3,1x,i15)') x,n
end program
"""

with tempfile.TemporaryDirectory() as work:
    def run(*cmd):
        return subprocess.run(cmd, cwd=work, capture_output=True, text=True, timeout=60)

    path = Path(work, "test.f90")
    path.write_text(source)
    build = run(args.gnu, "-std=f2018", path, "-o", "gnu")
    assert build.returncode == 0, build
    gnu, candidate = run("./gnu"), run(args.candidate, path)
    assert gnu.returncode == candidate.returncode == 0 and gnu.stdout == candidate.stdout, (gnu, candidate)
    assert gnu.stdout.split() == ["3.125", "35184372088832"]

    # Source module named ISO_FORTRAN_ENV still wins when nature is omitted.
    path.write_text("""module iso_fortran_env
  integer, parameter :: real64 = 12
end module
program shadowed
  use iso_fortran_env
  implicit none
  print '(i8)', real64
end program
""")
    build = run(args.gnu, "-std=f2018", path, "-o", "gnu")
    assert build.returncode == 0, build
    gnu, candidate = run("./gnu"), run(args.candidate, path)
    assert gnu.returncode == candidate.returncode == 0 and gnu.stdout == candidate.stdout, (gnu, candidate)
    assert gnu.stdout.split() == ["12"]
