"""WHERE permits verified read-only ordinary module math."""
import argparse
from pathlib import Path
import subprocess
import tempfile

parser = argparse.ArgumentParser()
parser.add_argument("--candidate", required=True, type=Path)
parser.add_argument("--gnu", required=True, type=Path)
args = parser.parse_args()
source = Path(__file__).with_name("case.f90").read_text()


def run(cmd, cwd, good=True):
    r = subprocess.run(cmd, cwd=cwd, capture_output=True, text=True, timeout=20)
    assert (r.returncode == 0) == good, (cmd, r.returncode, r.stdout, r.stderr)
    assert "Backtrace" not in r.stderr, r.stderr
    return r.stdout


with tempfile.TemporaryDirectory() as cwd:
    src = Path(cwd) / "case.f90"
    exe = Path(cwd) / "reference"
    gnu, candidate = args.gnu.resolve(), args.candidate.resolve()
    src.write_text(source)
    run([gnu, "-fcheck=all", src, "-o", exe], cwd)
    expected = run([exe], cwd)
    assert expected.split() == ["3.00", "-2.00", "7.00", "-2.00"], expected
    run([candidate, "--check", src], cwd)
    assert run([candidate, src], cwd) == expected
    for variant in [
        source.replace("        out = work", "        print *, work\n        out = work"),
        source.replace("    implicit none\ncontains", "    implicit none\n    real :: state\ncontains").replace(
            "        out = work", "        state = 42.0\n        out = work"),
    ]:
        assert variant != source
        src.write_text(variant)
        run([candidate, "--check", src], cwd, good=False)
