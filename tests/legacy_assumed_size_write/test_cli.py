"""Bare END and checked element/section value-result assumed-size arrays."""
import argparse
from pathlib import Path
import subprocess
import tempfile

parser = argparse.ArgumentParser()
parser.add_argument("--candidate", required=True, type=lambda x: Path(x).resolve())
parser.add_argument("--gnu", required=True, type=lambda x: Path(x).resolve())
args = parser.parse_args()
case = Path(__file__).resolve().parent

with tempfile.TemporaryDirectory() as root:
    wd = Path(root)
    exe = wd / "ref"

    def run(*argv):
        return subprocess.run(argv, cwd=wd, text=True, capture_output=True, timeout=30)

    for name, want in [
        ("bare_module", "3"),
        ("bare_internal", "3"),
        ("bare_typed_module", "3"),
        ("daxpy", "2 99 3 99 5 20 -99 26 -99 34 -99 20 -99 26 -99 34 -99 4 198 6 0 0 0 8 396 6 0 0 0"),
    ]:
        src = case / (name + ".f90")
        build = run(args.gnu, "-std=f2008", "-pedantic-errors", "-fcheck=all", src, "-o", exe)
        assert build.returncode == 0, build
        gnu, ff = run(exe), run(args.candidate, src)
        assert gnu.returncode == ff.returncode == 0, (gnu, ff)
        assert gnu.stdout.split() == ff.stdout.split() == want.split(), (gnu, ff)
        print("PASS:", name)

    wrong_name = case / "wrong_name.f90"
    assert run(args.gnu, "-std=f2008", "-pedantic-errors", "-fsyntax-only", wrong_name).returncode != 0
    ff = run(args.candidate, "--check", wrong_name)
    assert ff.returncode != 0 and "name does not match" in ff.stderr, ff
    print("PASS: mismatched explicit END name")
    src = (case / "daxpy.f90").read_text()
    for name, old, new in [
        ("alias", "a,-2,b,2", "a,-2,a,2"),
        ("out-of-bounds", "a,-2,b,2", "a,-2,b,3"),
        ("second writer", "        if (n<=0", "        x(1)=1d0\n        if (n<=0"),
        ("open-ended write", "y(1:m)=y(1:m)", "y(1:)=y(1:m)"),
    ]:
        changed = wd / "negative.f90"
        changed.write_text(src.replace(old, new))
        ff = run(args.candidate, changed)
        assert ff.returncode != 0 and not ff.stdout, (name, ff)
        print("PASS:", name)
