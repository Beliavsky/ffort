"""Compare a guarded multi-statement, read-only weighted callback with GNU."""
import argparse
import pathlib
import subprocess
import tempfile

p = argparse.ArgumentParser()
p.add_argument("--candidate", required=True, type=pathlib.Path)
p.add_argument("--gnu", required=True, type=pathlib.Path)
a = p.parse_args()
source = pathlib.Path(__file__).with_name("case.f90").read_text()


def run(args, cwd, good=True):
    r = subprocess.run(args, cwd=cwd, capture_output=True, text=True, input="1.25\n-2.50\n", timeout=20)
    assert (r.returncode == 0) == good, (args, r.returncode, r.stdout, r.stderr)
    return r


with tempfile.TemporaryDirectory() as cwd:
    case = pathlib.Path(cwd) / "case.f90"
    exe = pathlib.Path(cwd) / "gnu"
    case.write_text(source)
    run([a.gnu.resolve(), "-fcheck=all", case, "-o", exe], cwd)
    expected = run([exe], cwd).stdout
    run([a.candidate.resolve(), "--check", case], cwd)
    assert run([a.candidate.resolve(), case], cwd).stdout == expected

    assert expected.split() == ["0.46", "0.00", "1.00", "1.25", "0.00", "0.00", "1.00", "-2.50"]

    for variant in [
        source.replace("    distance = sum", "    print *, shift\n    distance = sum"),
        source.replace("    distance = sum", "    shift = 4.0\n    distance = sum"),
        source.replace("    real :: distance", "    real, save :: distance"),
    ]:
        assert variant != source
        case.write_text(variant)
        result = run([a.candidate.resolve(), "--check", case], cwd, good=False)
        assert "Backtrace" not in result.stderr, result.stderr
