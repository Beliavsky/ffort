"""Check value/result for disjoint columns and guard the owning allocation."""
import argparse
from pathlib import Path
import subprocess
import tempfile

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("--candidate", required=True)
parser.add_argument("--gnu", required=True)
args = parser.parse_args()
source = Path(__file__).with_name("columns.f90").read_text(encoding="ascii")

with tempfile.TemporaryDirectory() as temp:
    path = Path(temp, "columns.f90")

    def run(*argv):
        return subprocess.run(argv, cwd=temp, capture_output=True, text=True, timeout=60)

    for text in [source, source.replace("call swap_adjacent", "call update_pair")]:
        path.write_text(text, encoding="ascii")
        built = run(args.gnu, "-std=f2018", "-fcheck=all", path, "-o", "gnu")
        assert built.returncode == 0, built
        gnu, ffort = run("./gnu"), run(args.candidate, path)
        assert gnu.returncode == ffort.returncode == 0, (gnu, ffort)
        assert gnu.stdout == ffort.stdout, (gnu, ffort)
        assert ffort.stdout.split() == "11 22 23 21 32 33 31 14 15".split()

    for old, new, message in [
        ("stripe(start:,j+1)", "stripe(start:,j)", "overlapping actual arguments"),
        ("stripe(start:,j+1)", "stripe(start:,j+4)", "out of bounds"),
        ("stripe(start:,j+1)", "stripe(start::2,j+1)", "requires pointer dummy"),
        ("right=old+1", "right=old+1\n        deallocate(stripe)\n        allocate(stripe(3,3))",
         "module actual also referenced"),
    ]:
        path.write_text(source.replace(old, new, 1), encoding="ascii")
        ffort = run(args.candidate, path)
        assert ffort.returncode != 0 and message in ffort.stderr.lower(), ffort
