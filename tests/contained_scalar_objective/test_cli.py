"""Compare a scalar objective of a readonly REAL vector with gfortran."""
import argparse
from pathlib import Path
import subprocess
import tempfile

parser = argparse.ArgumentParser()
parser.add_argument("--candidate", required=True, type=Path)
parser.add_argument("--gnu", required=True, type=Path)
args = parser.parse_args()
case_text = Path(__file__).with_name("case.f90").read_text()


def run(cmd, cwd, succeeds=True):
    proc = subprocess.run(cmd, cwd=cwd, capture_output=True, text=True, timeout=20)
    assert (proc.returncode == 0) == succeeds, (cmd, proc.returncode, proc.stdout, proc.stderr)
    assert "Backtrace" not in proc.stderr, proc.stderr
    return proc.stdout


with tempfile.TemporaryDirectory() as tmp:
    src = Path(tmp) / "case.f90"
    exe = Path(tmp) / "reference"
    candidate, gnu = args.candidate.resolve(), args.gnu.resolve()
    for source in [case_text, case_text.replace("real", "real(kind=8)").replace("0.0", "0.0_8").replace(
        "2.0", "2.0_8").replace("5.0", "5.0_8").replace("11.0", "11.0_8").replace("x-1.0", "x-1.0_8")]:
        src.write_text(source)
        run([gnu, "-fcheck=all", "-ffpe-trap=invalid,zero,overflow", src, "-o", exe], tmp)
        expected = run([exe], tmp)
        assert expected.split() == ["117.00", "0.00"], expected
        run([candidate, "--check", src], tmp)
        assert run([candidate, src], tmp) == expected

    for variant in [
        case_text.replace("    score=sum", "    print *, 1\n    score=sum"),
        case_text.replace("    score=sum", "    x(1) = 0.0\n    score=sum"),
        case_text.replace("b=f(x(:0))", "b=f(x(:0))+1.0"),
        case_text.replace("b=f(x(:0))", "b=f(x(1))"),
    ]:
        assert variant != case_text
        src.write_text(variant)
        run([candidate, "--check", src], tmp, succeeds=False)

    # Re-enter the containing procedure with a different target. The child
    # must pick up the current parent's handle, not the preceding activation.
    alternate = case_text.replace(
        "    real :: x(3),a,b",
        """    interface
        function other(x)
            implicit none
            real, intent(in) :: x(:)
            real :: other
        end function
    end interface
    real :: x(3),a,b""",
    ).replace(
        "    print '(2f9.2)', a,b\n",
        """    print '(2f9.2)', a,b
    call objectives(x,other,a,b)
    print '(2f9.2)', a,b
""",
    ) + """
function other(x)
    implicit none
    real, intent(in) :: x(:)
    real :: other
    other = 2.0 * sum(x)
end function
"""
    src.write_text(alternate)
    run([gnu, "-fcheck=all", src, "-o", exe], tmp)
    expected = run([exe], tmp)
    assert expected.split() == ["117.00", "0.00", "36.00", "0.00"], expected
    run([candidate, "--check", src], tmp)
    assert run([candidate, src], tmp) == expected
