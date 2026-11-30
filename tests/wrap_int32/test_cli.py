"""Check the opt-in INTEGER(4) binary arithmetic lane; keep every default guard."""
import argparse
from pathlib import Path
import subprocess
import tempfile

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("--candidate", required=True)
parser.add_argument("--gnu", required=True)
args = parser.parse_args()

source = """
module arith
    implicit none
contains
    subroutine report(h)
        integer, intent(in) :: h
        integer :: x(2), y(2)
        x=[h,-h]
        y=x+[1,-2]
        print '(5i14)', h+1, -h-2, h*2, y
    end subroutine
end module
program probe
    use arith, only: report
    implicit none
    integer :: h
    h=huge(h)
    call report(h)
end program
"""

with tempfile.TemporaryDirectory() as temp:
    path = Path(temp, "wrap.f90")

    def run(*argv):
        return subprocess.run(argv, cwd=temp, capture_output=True, text=True, timeout=60)

    path.write_text(source, encoding="ascii")
    native = run(args.gnu, "-std=f2018", "-O0", "-fwrapv", "-fcheck=all", path, "-o", "gnu")
    assert native.returncode == 0, native
    gnu, ffort = run("./gnu"), run(args.candidate, "--wrap-int32", path)
    assert gnu.returncode == ffort.returncode == 0, (gnu, ffort)
    assert gnu.stdout == ffort.stdout, (gnu, ffort)
    assert ffort.stdout.split() == "-2147483648 2147483647 -2 -2147483648 2147483647".split()

    default = run(args.candidate, path)
    assert default.returncode and "integer overflow" in default.stderr.lower(), default
    check = run(args.candidate, "--check", "--wrap-int32", path)
    assert check.returncode == 0 and not check.stdout, check
    for declaration, expression, diagnostic in [
        ("integer(kind=8) :: h", "h+1_8", "integer overflow"),
        ("integer :: h", "h/0", "division by zero"),
        ("integer :: h", "a(h+1)", "out of bounds"),
    ]:
        path.write_text(f"program p\n{declaration}\ninteger :: a(1)=[17]\n"
                        f"h=huge(h)\nprint *,{expression}\nend program\n", encoding="ascii")
        actual = run(args.candidate, "--wrap-int32", path)
        assert actual.returncode and diagnostic in actual.stderr.lower(), actual
    path.write_text("program p\ninteger, parameter :: h=huge(1)+1\nprint *,h\nend program\n", encoding="ascii")
    fold = run(args.candidate, "--wrap-int32", path)
    assert fold.returncode and "integer overflow" in fold.stderr.lower(), fold
    repl = run(args.candidate, "--interactive", "--wrap-int32")
    assert repl.returncode != 0 and "requires batch mode" in repl.stderr.lower(), repl
