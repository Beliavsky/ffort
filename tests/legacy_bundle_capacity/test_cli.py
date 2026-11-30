"""Unrelated checked legacy dummies do not consume a bundle-wide quota."""
import argparse
from pathlib import Path
import subprocess
import tempfile

parser = argparse.ArgumentParser()
parser.add_argument("--candidate", required=True)
parser.add_argument("--gnu", required=True)
args = parser.parse_args()


def program(count):
    kernels = "\n".join(
        f"""
  subroutine kernel{i}(n,a,value)
    integer :: n
    real(8) :: a(n)
    real(8), intent(out) :: value
    value=a(1)+a(n)+{i}
  end subroutine"""
        for i in range(1, count + 1)
    )
    return f"""module many_kernels
  implicit none
contains
{kernels}
  subroutine exercise(n,a,first,last)
    integer,intent(in) :: n
    real(8),intent(in) :: a(n)
    real(8),intent(out) :: first,last
    call kernel1(n,a,first)
    call kernel{count}(n,a,last)
  end subroutine
end module
program verify
  use many_kernels
  implicit none
  real(8) :: a(3),first,last
  a=[2d0,3d0,4d0]
  call exercise(3,a,first,last)
  print *,first,last,a
end program
"""


with tempfile.TemporaryDirectory() as tmp:
    def run(*cmd):
        return subprocess.run(cmd, cwd=tmp, text=True, capture_output=True, timeout=45)

    fixture = Path(tmp, "bundle.f90")
    for count in [16, 17, 32, 128]:
        fixture.write_text(program(count))
        result = run(args.gnu, "-std=f2018", "-fcheck=all", "bundle.f90", "-o", "reference")
        assert result.returncode == 0, result
        for cmd in [("./reference",), (args.candidate, "bundle.f90")]:
            result = run(*cmd)
            assert result.returncode == 0 and list(map(float, result.stdout.split())) == [
                7, 6 + count, 2, 3, 4
            ], result
    for inserted in ["a(1)=42d0", "n=2"]:
        source = program(32).replace("    value=a(1)+a(n)+32", f"    {inserted}\n    value=a(1)+a(n)+32")
        fixture.write_text(source)
        result = run(args.candidate, "bundle.f90")
        assert result.returncode != 0 and not result.stdout, result
