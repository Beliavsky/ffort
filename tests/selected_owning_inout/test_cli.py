"""Check selected owning-record INOUT against GNU Fortran."""
import argparse
import subprocess
import tempfile
from pathlib import Path

parser = argparse.ArgumentParser()
parser.add_argument("--candidate", required=True)
parser.add_argument("--gnu", required=True)
args = parser.parse_args()
entry = Path(__file__).with_name("case.f90").read_text()
call = "call sweep_reg_add_var(asweep,res(j),k_added(ifwd))"
with tempfile.TemporaryDirectory() as tmp:
    def run(*argv):
        return subprocess.run(argv, cwd=tmp, capture_output=True, text=True, timeout=60)

    case = Path(tmp, "case.f90")

    def compare(source):
        case.write_text(source)
        compiled = run(args.gnu, "-std=f2018", "-fcheck=all", case, "-o", "gnu")
        assert compiled.returncode == 0, compiled
        gnu, candidate = run("./gnu"), run(args.candidate, case)
        assert gnu.returncode == candidate.returncode == 0 and gnu.stdout == candidate.stdout, (gnu, candidate)
        return candidate.stdout.split()

    assert compare(entry) == [
        "4", "5", "5.00", "12", "0.25", "5.00", "2", "4", "1.25", "7.00", "2", "4", "2.25", "9.00"
    ]

    case.write_text(entry.replace(call, call.replace("res(j)", "(res(j))")))
    result = run(args.candidate, "--check", case)
    assert result.returncode != 0, result

    case.write_text(entry.replace(call, call.replace("res(j)", "res(j+99)")))
    result = run(args.candidate, case)
    assert result.returncode != 0 and "bound" in result.stderr.lower(), result

    disjoint = entry.replace(
        "subroutine sweep_reg_add_var(asweep,res,k_added)",
        "subroutine sweep_reg_add_var(asweep,res,k_added,other)",
    ).replace(
        "type(subset_reg_results), intent(inout) :: res\n",
        "type(subset_reg_results), intent(inout) :: res,other\n",
    ).replace(
        "   if (allocated(res%ivar))",
        "   other%sse=other%sse+100.0_dp\n   if (allocated(res%ivar))",
    ).replace(call, call[:-1] + ",res(1))")
    assert compare(disjoint)[5] == "205.00"

    case.write_text(disjoint.replace("k_added(ifwd),res(1))", "k_added(ifwd),res(j))"))
    result = run(args.candidate, case)
    assert result.returncode != 0 and "overlapping" in result.stderr.lower(), result

    # Each new record fits the opt-in per-record limit on its own, but the
    # two growth operations cannot jointly commit into the caller's frame.
    case.write_text("""module m
implicit none
type records
  real(kind=8), allocatable :: x(:)
  integer, allocatable :: y(:)
  integer :: ident
end type
contains
subroutine grow(a,b,n)
  type(records), intent(inout) :: a,b
  integer, intent(in) :: n
  allocate(a%x(n),b%x(n))
end subroutine
end module
program p
use m
implicit none
type(records), allocatable :: r(:)
allocate(r(2))
call grow(r(1),r(2),12000)
print *, "unreachable"
end program
""")
    result = run(args.candidate, "--large-component-records", case)
    assert result.returncode != 0 and "frame limit exceeded in selected INOUT copy-out" in result.stderr, result
    assert result.stdout == "", result
