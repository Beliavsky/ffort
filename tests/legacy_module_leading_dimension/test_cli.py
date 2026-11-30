"""Explicit-shape module dummies with separate leading and active dimensions."""
import argparse
from pathlib import Path
import subprocess
import tempfile

parser = argparse.ArgumentParser()
parser.add_argument("--candidate", required=True, type=lambda x: Path(x).resolve())
parser.add_argument("--gnu", required=True, type=lambda x: Path(x).resolve())
args = parser.parse_args()
cases = Path(__file__).resolve().parent

with tempfile.TemporaryDirectory() as tmp:
    wd = Path(tmp)
    native = wd / "ref"

    def run(*argv):
        return subprocess.run(argv, cwd=wd, text=True, capture_output=True, timeout=40)

    common = "101 102 -9 -9 105 106 -9 -9 9 10 -9 -9 1 2 -1"
    for name, want in [
        ("leading", common),
        ("assumed", common),
        ("forward", common + " 10 -2 107"),
    ]:
        source = cases / (name + ".f90")
        build = run(args.gnu, "-std=f2008", "-pedantic-errors", "-fcheck=all", source, "-o", native)
        assert build.returncode == 0, build
        gnu, ffort = run(native), run(args.candidate, source)
        assert gnu.returncode == ffort.returncode == 0, (gnu, ffort)
        assert gnu.stdout.split() == ffort.stdout.split() == want.split(), (gnu, ffort)
        print("PASS:", name, "preserves leading stride, padding, trailing columns, and scalar outputs")

    source = cases / "leading.f90"
    for pattern, new, expected in [
        ("a,4,2,2", "a,4,5,2", "bound"),
        ("a,4,2,2", "a,8,2,2", "fewer elements"),
        ("do j=1,n", "lda=2\n        do j=1,n", "without INTENT"),
    ]:
        changed = wd / "invalid.f90"
        changed.write_text(source.read_text().replace(pattern, new))
        ff = run(args.candidate, changed)
        assert ff.returncode != 0 and not ff.stdout and expected.lower() in ff.stderr.lower(), ff
        print("PASS: rejected", new)

    # An INTENT(OUT) child's unwritten cell must become undefined through
    # the wrapper, while a cell outside that association stays initialized.
    source = cases / "forward.f90"
    changed = wd / "invalid.f90"
    changed.write_text(source.read_text().replace("int(work(1)),int(work(3))", "int(work(2)),int(work(3))"))
    ff = run(args.candidate, changed)
    assert ff.returncode != 0 and "uninitialized" in ff.stderr.lower(), ff
    print("PASS: child INTENT(OUT) propagates undefined cell")

    changed.write_text(source.read_text().replace(
        "call child(a,lda,m,n,pivot,work)", "call child(a,m,m,n,pivot,work)"))
    ff = run(args.candidate, "--check", changed)
    assert ff.returncode != 0 and "without INTENT" in ff.stderr, ff
    print("PASS: rejects differing leading dimension in nested association")
