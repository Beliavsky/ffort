"""Direct MAIN calls of read-only scalar objectives take owned row snapshots."""
import argparse
from pathlib import Path
import subprocess
import tempfile

parser = argparse.ArgumentParser()
parser.add_argument("--candidate", required=True, type=Path)
parser.add_argument("--gnu", required=True, type=Path)
args = parser.parse_args()
source = Path(__file__).with_name("case.f90").read_text()


def run(cmd, cwd, good=True):
    r = subprocess.run(cmd, cwd=cwd, capture_output=True, text=True, timeout=20)
    assert (r.returncode == 0) == good, (cmd, r.returncode, r.stdout, r.stderr)
    assert "Backtrace" not in r.stderr, r.stderr
    return r.stdout


with tempfile.TemporaryDirectory() as cwd:
    src = Path(cwd) / "case.f90"
    exe = Path(cwd) / "reference"
    gnu, candidate = args.gnu.resolve(), args.candidate.resolve()
    src.write_text(source)
    run([gnu, "-fcheck=all", src, "-o", exe], cwd)
    expected = run([exe], cwd)
    assert expected.split() == ["35.00", "41.00"], expected
    run([candidate, "--check", src], cwd)
    assert run([candidate, src], cwd) == expected
    helper = """module numerics
    implicit none
contains
    real function double_value(x)
        real, intent(in) :: x
        double_value = 2.0*x
    end function
end module

""" + source.replace("function objective(point)\n    implicit none",
                    "function objective(point)\n    use numerics, only: double_value\n    implicit none").replace(
                        "sum(point**2)", "double_value(point(3)) + point(1)**2")
    src.write_text(helper)
    run([gnu, "-fcheck=all", src, "-o", exe], cwd)
    expected = run([exe], cwd)
    assert expected.split() == ["11.00", "-11.00"], expected
    run([candidate, "--check", src], cwd)
    assert run([candidate, src], cwd) == expected

    for variant in [
        helper.replace("        double_value = 2.0*x", "        print *, x\n        double_value = 2.0*x"),
        helper.replace("    implicit none\ncontains", "    implicit none\n    real :: state\ncontains").replace(
            "        double_value = 2.0*x", "        state = x\n        double_value = 2.0*x"),
        source.replace("real :: p(2,3), y(2)", "real, target :: p(2,3), y(2)"),
        source.replace("    objective = sum", "    print *, point\n    objective = sum"),
        source.replace("objective(p(i,:))", "objective(p(i,1))"),
    ]:
        assert variant != source
        src.write_text(variant)
        run([candidate, "--check", src], cwd, good=False)
