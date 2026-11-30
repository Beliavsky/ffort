"""Literal external READ uses only explicitly connected, authorized resources."""
import argparse
import subprocess
import tempfile
from pathlib import Path

parser = argparse.ArgumentParser()
parser.add_argument("--candidate", required=True)
parser.add_argument("--gnu", required=True)
args = parser.parse_args()
source = Path(__file__).with_name("numeric-read.f90").read_text(encoding="utf-8")
with tempfile.TemporaryDirectory() as temp:
    path = Path(temp, "numeric-read.f90")
    payload = Path(temp, "fixture.dat")
    payload.write_bytes(b"\n! '# slash /\nheader 3\nheader 4\nCOLUMN\n312\nMA 1 2 3 4\n")

    def run(*argv):
        return subprocess.run(argv, cwd=temp, capture_output=True, text=True, timeout=60)

    path.write_text(source, encoding="utf-8")
    gnu = run(args.gnu, "-std=f2018", "-fcheck=all", path, "-o", "gnu")
    assert gnu.returncode == 0, gnu
    gnu = run("./gnu")
    candidate = run(args.candidate, "--resource", "fixture.dat=fixture.dat", path)
    assert gnu.returncode == candidate.returncode == 0, (gnu, candidate)
    assert gnu.stdout == candidate.stdout == "COLUMN 312\nMA  1.  2.  3.  4.\nT\n"

    path.write_text(source.replace("read (8, *)", "read (9, *)"), encoding="utf-8")
    candidate = run(args.candidate, "--resource", "fixture.dat=fixture.dat", path)
    assert candidate.returncode != 0 and "not explicitly bound" in candidate.stderr, candidate

    # Numeric unit 5 is not an implicit standard-input capability.
    path.write_text(source.replace("read (8, *)", "read (5, *)"), encoding="utf-8")
    candidate = run(args.candidate, "--resource", "fixture.dat=fixture.dat", path)
    assert candidate.returncode != 0 and "not explicitly bound" in candidate.stderr, candidate

    for unit in ("-10", "0", "8_8", "(8)", "4+4"):
        path.write_text(source.replace("read (8, *)", f"read ({unit}, *)"), encoding="utf-8")
        candidate = run(args.candidate, "--check", path)
        assert candidate.returncode != 0 and "External READ requires" in candidate.stderr, candidate
