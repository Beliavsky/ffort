"""Run complete external overload sets and reject unproved dispatch."""
import argparse
from pathlib import Path
import subprocess
import tempfile

cli = argparse.ArgumentParser(description=__doc__)
cli.add_argument("--candidate", type=Path, required=True)
cli.add_argument("--gnu", type=Path, required=True)
args = cli.parse_args()
ff, gnu = args.candidate.resolve(), args.gnu.resolve()
src = Path(__file__).with_name("case.f90").read_text()

with tempfile.TemporaryDirectory() as tmp:
    wd = Path(tmp)
    f = wd / "example.f90"
    exe = wd / "reference.exe"

    def run(*argv):
        return subprocess.run(argv, cwd=wd, capture_output=True, text=True, timeout=35)

    f.write_text(src)
    ref = run(gnu, "-std=f2018", "-fcheck=all", f, "-o", exe)
    assert ref.returncode == 0, ref
    a, b = run(ff, f), run(exe)
    assert a.returncode == b.returncode == 0 and a.stdout == b.stdout, (a, b)
    assert a.stdout.split() == ["22", "8.0", "6.0", "7.0", "8.0"], a
    entity_shape = src.replace(
        "real, dimension(:), intent(in) :: x",
        "real, intent(in) :: x(:)",
    ).replace(
        "real, dimension(:), intent(out) :: y",
        "real, intent(out) :: y(:)",
    )
    f.write_text(entity_shape)
    entity = run(ff, f)
    assert entity.returncode == 0 and entity.stdout == b.stdout, entity

    # An unused public interface may be declared and imported before linking
    # its implementations. This does not authorize dispatch to a partial set.
    unnamed = src.split("\nsubroutine transform_i(", 1)[0].split("\nprogram example", 1)[0]
    unused = unnamed + """
program unused_interface
    implicit none
    integer :: n
    call inner(n)
    if (n /= 7) error stop
end program

subroutine inner(n)
    use interfaces, only: transform
    implicit none
    integer, intent(out) :: n
    integer, parameter :: answer = 7
    n = answer
end subroutine
"""
    f.write_text(unused)
    independent = run(ff, f)
    assert independent.returncode == 0, independent
    for bad in (
        src.split("\nsubroutine transform_v(", 1)[0],
        src.replace(
            "    real, intent(in) :: x\n    real, intent(out) :: y\n    y =",
            "    integer, intent(in) :: x\n    real, intent(out) :: y\n    y =",
        ),
        src.replace("    call transform(2, a)", "    call transform(.true., a)"),
        src.replace("    call transform(2, a)", "    call transform(y=a, z=2)"),
        src.replace("    call transform(t, a)", "    call transform(a, a)"),
        src.replace("    call transform(input, work)", "    call transform(input, input)"),
        src.replace("    use interfaces, only: transform\n    implicit none\n    integer, intent(inout)",
                    "    implicit none\n    integer, intent(inout)"),
    ):
        f.write_text(bad)
        denied = run(ff, "--check", f)
        assert denied.returncode == 1 and "Backtrace" not in denied.stderr, denied
print("PASS complete named external overloads, keyword/kind/rank dispatch, and scope/alias guards")
