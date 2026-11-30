"""The objective auxiliary module exposes only a checked terminal dimension diagnostic."""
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
    assert expected.split() == ["35.00", "41.00"], expected
    run([candidate, "--check", src], cwd)
    assert run([candidate, src], cwd) == expected
    src.write_text(source.replace("size(coordinate) /= 3", "size(coordinate) /= 4"))
    run([gnu, "-fcheck=all", src, "-o", exe], cwd)
    reference = subprocess.run([exe], cwd=cwd, capture_output=True, text=True, timeout=20)
    actual = subprocess.run([candidate, src], cwd=cwd, capture_output=True, text=True, timeout=20)
    assert (reference.returncode, actual.returncode) == (0, 0), (reference, actual)
    assert reference.stdout.split() == actual.stdout.split()
    assert "Invalid point:" in actual.stdout and "bad dimensions" in actual.stderr

    for variant in [
        source.replace("    if (size(coordinate) /= 3) call ", "    call "),
        source.replace("        stop 'bad dimensions'", "        return"),
        source.replace("        stop 'bad dimensions'", "        write (*,*) 'extra output'\n        stop 'bad dimensions'"),
    ]:
        assert variant != source
        src.write_text(variant)
        run([candidate, "--check", src], cwd, good=False)
