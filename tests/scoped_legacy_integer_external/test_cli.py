"""Caller-local type declaration resolves a bundled integer external."""
import argparse
from pathlib import Path
import subprocess
import tempfile

parser = argparse.ArgumentParser()
parser.add_argument("--candidate", required=True, type=lambda p: Path(p).resolve())
parser.add_argument("--gnu", required=True, type=lambda p: Path(p).resolve())
args = parser.parse_args()
sources = Path(__file__).resolve().parent

with tempfile.TemporaryDirectory() as tmp:
    wd = Path(tmp)
    main, outer, residue = (sources / n for n in ("main.f90", "outer.f90", "residue.f90"))

    def run(*argv):
        return subprocess.run(argv, cwd=wd, text=True, capture_output=True, timeout=40)

    native = wd / "native"
    build = run(args.gnu, "-std=f2008", "-pedantic-errors", "-fcheck=all", main, outer, residue, "-o", native)
    assert build.returncode == 0, build
    gnu = run(native)
    for order in [(main, outer, residue), (main, residue, outer)]:
        ffort = run(args.candidate, *order)
        assert gnu.returncode == ffort.returncode == 0, (gnu, ffort)
        assert gnu.stdout.split() == ffort.stdout.split() == ["2", "1", "6"], (gnu, ffort)
    print("PASS: scoped integer external call in both ordered bundles")

    bad_outer = wd / "bad_outer.f90"
    for old, new in [
        ("hi, residue", "hi"),
        ("hi, residue", "hi\n    integer(8) :: residue"),
        ("residue(value-lo,hi-lo+1)", "residue(value-lo)"),
        ("w=lo+residue", "residue=3\n        w=lo+residue"),
    ]:
        bad_outer.write_text(outer.read_text().replace(old, new))
        ffort = run(args.candidate, "--check", main, bad_outer, residue)
        assert ffort.returncode != 0, (new, ffort)
    missing = run(args.candidate, "--check", main, outer)
    assert missing.returncode != 0, missing
    bad_residue = wd / "bad_residue.f90"
    bad_residue.write_text(residue.read_text().replace("r=mod(i,j)", "i=i+1\n    r=mod(i,j)"))
    ffort = run(args.candidate, "--check", main, outer, bad_residue)
    assert ffort.returncode != 0, ffort
    print("PASS: absent or wrong declaration, wrong arity, data/pseudo-procedure collision, missing target and writable dummy rejected")

    fatal = wd / "fatal.f90"
    fatal.write_text(main.read_text().replace("wrap(-1,1,3)", "wrap(-1,1,0)"))
    build = run(args.gnu, "-std=f2008", "-pedantic-errors", "-fcheck=all", fatal, outer, residue, "-o", native)
    assert build.returncode == 0, build
    gnu, ffort = run(native), run(args.candidate, fatal, outer, residue)
    assert gnu.returncode == ffort.returncode == 1 and gnu.stdout == ffort.stdout, (gnu, ffort)
    assert "invalid divisor" in ffort.stdout and "STOP 1" in ffort.stderr, ffort
    print("PASS: zero divisor preserves formatted diagnostic and STOP code")

    other = sources / "subroutine_caller.f90"
    build = run(args.gnu, "-std=f2008", "-pedantic-errors", "-fcheck=all", other, "-o", native)
    assert build.returncode == 0, build
    gnu, ffort = run(native), run(args.candidate, other)
    assert gnu.returncode == ffort.returncode == 0, (gnu, ffort)
    assert gnu.stdout.split() == ffort.stdout.split() == ["1", "12"], (gnu, ffort)
    print("PASS: subroutine caller resolves external; actual array indexing in another scope is unchanged")
