"""Check that CASE clauses and assignments to CASE are distinguished."""
import argparse
import subprocess
import tempfile
from pathlib import Path

parser = argparse.ArgumentParser()
parser.add_argument("--candidate", required=True)
parser.add_argument("--gnu", required=True)
args = parser.parse_args()

with tempfile.TemporaryDirectory() as temp:
    def run(*argv):
        return subprocess.run(argv, cwd=temp, capture_output=True, text=True, timeout=60)

    for file, expected in [("scalar.f90", ["24"]), ("array.f90", ["7", "4"])]:
        path = Path(__file__).with_name(file).resolve()
        compiler = run(args.gnu, "-std=f2018", "-fcheck=all", path, "-o", "gnu")
        assert compiler.returncode == 0, compiler
        gnu, candidate = run("./gnu"), run(args.candidate, path)
        assert gnu.returncode == candidate.returncode == 0, (gnu, candidate)
        assert gnu.stdout.split() == candidate.stdout.split() == expected, (gnu, candidate)
