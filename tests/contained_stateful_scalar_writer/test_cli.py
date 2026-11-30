"""A checked contained trial maintains scalar OUT and private numeric module-state identity."""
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
    assert expected.split() == ["11.0", "9.0", "1", "9.0", "7.0", "2"], expected
    run([candidate, "--check", src], cwd)
    assert run([candidate, src], cwd) == expected
    for variant in [
        source.replace("value = trial(2.0)", "value = trial(2.0) + 1.0"),
        source.replace("call take(draw)", "call take(best)"),
        source.replace("    draws = draws + 1", "    open(12, file='forbidden')\n    draws = draws + 1"),
    ]:
        assert variant != source
        src.write_text(variant)
        run([candidate, "--check", src], cwd, good=False)
