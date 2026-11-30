"""Check label formats with literal and runtime external units."""
import argparse
import subprocess
import tempfile
from pathlib import Path

parser = argparse.ArgumentParser()
parser.add_argument("--candidate", required=True)
parser.add_argument("--gnu", required=True)
args = parser.parse_args()
source = Path(__file__).with_name("unit-format.f90").read_text(encoding="utf-8")

with tempfile.TemporaryDirectory() as temp:
    path = Path(temp, "unit-format.f90")

    def run(*argv):
        return subprocess.run(argv, cwd=temp, capture_output=True, text=True, timeout=60)

    path.write_text(source, encoding="utf-8")
    gnu = run(args.gnu, "-std=f2018", "-fcheck=all", path, "-o", "gnu")
    assert gnu.returncode == 0, gnu
    gnu, ffort = run("./gnu"), run(args.candidate, path)
    assert ffort.returncode == gnu.returncode == 0, (gnu, ffort)
    assert ffort.stdout == gnu.stdout == "\nHEADER\nVALUE: 23\nVALUE: 42\nTEXT:LAST\n"

    for text, expected in [
        (source.replace("fmt=090)", "fmt=091)"), "A FORMAT in this program unit"),
        (source.replace("fmt=90) 23", "fmt=90, advance='no') 23"), "last WRITE control"),
        (source.replace("90      format('VALUE:', i3)", "90      format('VALUE:', a3)"), "item type differ"),
    ]:
        path.write_text(text, encoding="utf-8")
        ffort = run(args.candidate, "--check", path)
        assert ffort.returncode and expected.lower() in ffort.stderr.lower(), ffort
