"""Named default LOGICAL selectors retain the default data representation."""
import argparse
import subprocess
import tempfile
from pathlib import Path

parser = argparse.ArgumentParser()
parser.add_argument("--candidate", required=True)
parser.add_argument("--gnu", required=True)
args = parser.parse_args()
source = Path(__file__).with_name("named-kind.f90").read_text(encoding="utf-8")
with tempfile.TemporaryDirectory() as temp:
    path = Path(temp, "source.f90")

    def run(*argv):
        return subprocess.run(argv, cwd=temp, capture_output=True, text=True, timeout=60)

    path.write_text(source, encoding="utf-8")
    compiler = run(args.gnu, "-std=f2018", "-fcheck=all", path, "-o", "gnu")
    assert compiler.returncode == 0, compiler
    gnu, candidate = run("./gnu"), run(args.candidate, path)
    assert gnu.returncode == candidate.returncode == 0, (gnu, candidate)
    assert gnu.stdout == candidate.stdout == "4 F T\n"

    for declaration, expected in [
        ("integer, parameter :: lgt = 8", "Only default LOGICAL kind 4"),
        ("integer, parameter :: lgt = 2", "Only default LOGICAL kind 4"),
        ("integer :: lgt = 4", "scalar INTEGER constant"),
        ("integer, parameter :: lgt(1) = [4]", "scalar INTEGER constant"),
    ]:
        path.write_text(source.replace("integer, parameter :: lgt = kind(.true.)", declaration), encoding="utf-8")
        candidate = run(args.candidate, "--check", path)
        assert candidate.returncode != 0 and expected.lower() in candidate.stderr.lower(), candidate
