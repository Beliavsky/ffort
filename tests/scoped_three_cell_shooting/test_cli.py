"""Closure, lifetime and shape checks for a scoped two-leg three-cell result."""
import argparse
from pathlib import Path
import subprocess
import tempfile

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("--candidate", type=Path, required=True)
parser.add_argument("--gnu", type=Path, required=True)
args = parser.parse_args()
candidate = args.candidate.resolve()
compiler = args.gnu.resolve()
source = Path(__file__).with_name("witness.f90").read_text(encoding="ascii")

with tempfile.TemporaryDirectory() as directory:
    p = Path(directory) / "shoot.f90"
    reference = Path(directory) / "reference"
    def run(*cmd):
        return subprocess.run(cmd, cwd=directory, capture_output=True, text=True, timeout=30)

    p.write_text(source, encoding="ascii")
    g = run(compiler, "-std=f2018", "-fcheck=all", p, "-o", reference)
    assert g.returncode == 0, g
    g, f = run(reference), run(candidate, p)
    assert g.returncode == f.returncode == 0 and g.stdout == f.stdout == "   -8.00\n", (g, f)

    held_path = source.replace("    total=residual_total(x)", "    call hold_path()\n    total=residual_total(x)", 1)
    held_path += """
subroutine hold_path()
    use local_path
    implicit none
    allocate(xp(2),yp(3,2))
end subroutine
"""
    p.write_text(held_path, encoding="ascii")
    f = run(candidate, p)
    assert f.returncode == 0 and f.stdout == g.stdout, f

    p.write_text(held_path.replace("allocate(xp(2),yp(3,2))", "allocate(xp(2))"), encoding="ascii")
    f = run(candidate, p)
    assert f.returncode != 0 and not f.stdout and "requires both targets allocated" in f.stderr, f

    wrong_size = source.replace("x(3), total", "x(4), total").replace("1.0,2.0,3.0]", "1.0,2.0,3.0,4.0]")
    p.write_text(wrong_size, encoding="ascii")
    f = run(candidate, p)
    assert f.returncode != 0 and not f.stdout and "requires three input elements" in f.stderr, f

    undefined_path = source.replace("xp(:) => null()", "xp(:)", 1)
    p.write_text(undefined_path, encoding="ascii")
    f = run(candidate, p)
    assert f.returncode != 0 and not f.stdout and "undefined" in f.stderr.lower(), f

    for wrong in (
        source.replace("d(1:3)=v(1:3)", "d(1:2)=v(1:2)"),
        source.replace("d(3)=v(1)+t", "d(3)=d(2)+t"),
        source.replace("d(3)=v(1)+t", "gain=7.0\n    d(3)=v(1)+t"),
        source.replace("call collect(tend,work,left_score)", "call collect(tend,work,work)"),
        source.replace("call collect(tend,work,left_score)", "call collect(tend,work,left_score)\n    call collect(tend,work,left_score)"),
    ):
        assert source != wrong
        p.write_text(wrong, encoding="ascii")
        f = run(candidate, "--check", p)
        assert f.returncode != 0 and not f.stdout and "Fortran runtime error" not in f.stderr, f
