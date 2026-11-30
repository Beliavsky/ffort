"""Compare callback reads of the current value of a public module scalar with GNU."""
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

    assert expected.split() == ["5.12", "21.25", "3.25", "1.25", "3.25", "17.50", "-0.50", "-2.50"]

    for variant in [
        source.replace("    score = sum(x)", "    shift = 4.0\n    score = sum(x)"),
        source.replace("real(sp) :: shift", "real(sp) :: shift, other_value"),
        source.replace("real(sp) :: shift", "real(sp), target :: shift"),
    ]:
        assert variant != source
        case.write_text(variant)
        result = run([a.candidate.resolve(), "--check", case], cwd, good=False)
        assert "Backtrace" not in result.stderr, result.stderr
