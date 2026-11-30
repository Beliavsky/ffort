"""Two readonly vector inputs, a checked sum extent, and a scalar output."""
import argparse
from pathlib import Path
import subprocess
import tempfile

parser = argparse.ArgumentParser()
parser.add_argument("--candidate", required=True, type=lambda x: Path(x).resolve())
parser.add_argument("--gnu", required=True, type=lambda x: Path(x).resolve())
args = parser.parse_args()
case = Path(__file__).resolve().with_name("case.f90")

with tempfile.TemporaryDirectory() as root:
    wd = Path(root)
    exe = wd / "ref"

    def run(*argv):
        return subprocess.run(argv, cwd=wd, text=True, capture_output=True, timeout=30)

    build = run(args.gnu, "-std=f2018", "-pedantic-errors", "-fcheck=all", case, "-o", exe)
    assert build.returncode == 0, build
    gnu, ffort = run(exe), run(args.candidate, case)
    assert gnu.returncode == ffort.returncode == 0, (gnu, ffort)
    assert gnu.stdout.split() == ffort.stdout.split() == "7 1 1 2 2 4 5 6 -99 0 1 1 2 2 4 5 6 -99".split(), (gnu, ffort)
    print("PASS: ordered merge, empty inputs and preserved tails")
    text = case.read_text()
    for label, old, new in [
        ("short input", "merge_count(4,a", "merge_count(5,a"),
        ("short output", "b(3),c(8)", "b(3),c(6)"),
        ("extent overflow", "merge_count(4,a", "merge_count(2147483647,a"),
        ("input modification", "    ia=1", "    a(1)=0d0\n    ia=1"),
        ("extent modification", "    ia=1", "    na=1\n    ia=1"),
        ("output aliases input", "3,b,n,c)", "3,b,n,a)"),
    ]:
        changed = wd / "negative.f90"
        changed.write_text(text.replace(old, new))
        result = run(args.candidate, changed)
        assert result.returncode != 0 and not result.stdout, (label, result)
        print("PASS:", label)
