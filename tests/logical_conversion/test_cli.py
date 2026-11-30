"""Exercise default-kind elemental LOGICAL conversion and its KIND selector."""
import argparse
from pathlib import Path
import subprocess
import tempfile


SOURCE = """program conversion
    implicit none
    integer, parameter :: k=kind(.true.)
    logical :: x(3), m(2,2), cube(2,2,2)
    x=[.true.,.false.,.true.]
    m=.false.
    m(1,2)=.true.
    cube=.true.
    cube(2,1,1)=.false.
    print '(3l2)', logical(kind=k, l=.not.x)
    print '(l2)', logical(.true.)
    print '(i2)', size(logical(x(1:0),4))
    print '(i2)', count(logical(l=m,kind=4))
    print '(i2)', count(logical(.not.cube))
end program
"""


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--candidate", required=True, type=Path)
    p.add_argument("--gnu", required=True)
    args = p.parse_args()
    with tempfile.TemporaryDirectory() as tmp:
        root = Path(tmp)
        source = root / "conversion.f90"
        exe = root / "reference.exe"

        def run(*command, error=None):
            result = subprocess.run(command, cwd=root, capture_output=True, timeout=30)
            if error is None:
                assert result.returncode == 0 and not result.stderr, result
            else:
                assert result.returncode != 0 and error in result.stderr, result
            return result.stdout

        source.write_text(SOURCE)
        run(args.gnu, "-O0", "-fcheck=all", source, "-o", exe)
        run(args.candidate.resolve(), "--check", source)
        assert run(args.candidate.resolve(), source) == run(exe)
        for old, new, error in [
            ("logical(.true.)", "logical(123)", b"LOGICAL L"),
            ("logical(.true.)", "logical(.true.,kind=8)", b"LOGICAL supports kind 4"),
            ("logical(.true.)", "logical(.true.,kind=[4])", b"scalar INTEGER constant"),
        ]:
            source.write_text(SOURCE.replace(old, new))
            run(args.candidate.resolve(), "--check", source, error=error)
        print("PASS: LOGICAL scalar, rank 1–3, empty, keyword, and invalid KIND tests")


if __name__ == "__main__":
    main()
