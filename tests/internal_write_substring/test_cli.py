"""Check fixed-length internal WRITE into a CHARACTER scalar substring."""
import argparse
import subprocess
import tempfile
from pathlib import Path

parser = argparse.ArgumentParser()
parser.add_argument("--candidate", required=True)
parser.add_argument("--gnu", required=True)
args = parser.parse_args()
source = Path(__file__).with_name("substring.f90").read_text(encoding="utf-8")

with tempfile.TemporaryDirectory() as temp:
    path = Path(temp, "substring.f90")

    def run(*argv):
        return subprocess.run(argv, cwd=temp, capture_output=True, text=True, timeout=60)

    path.write_text(source, encoding="utf-8")
    gnu = run(args.gnu, "-std=f2018", "-fcheck=all", path, "-o", "gnu")
    assert gnu.returncode == 0, gnu
    gnu, ffort = run("./gnu"), run(args.candidate, path)
    assert ffort.returncode == gnu.returncode == 0, (gnu, ffort)
    assert ffort.stdout == gnu.stdout == "|01234567 2.0  3.0  XYZ89|\n|xy    |\n|xya   |\n"

    for text, expected in [
        (source.replace("hi = 19", "hi = 25"), "substring bounds out of range"),
        (source.replace("hi = 19", "hi = 14"), "record exceeds CHARACTER length"),
        (source.replace("row = '01234567...........XYZ89'", ""), "requires an initialized base"),
    ]:
        path.write_text(text, encoding="utf-8")
        ffort = run(args.candidate, path)
        assert ffort.returncode and expected.lower() in ffort.stderr.lower(), ffort
