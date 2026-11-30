"""Compare point/weight scalar callbacks over saved REAL slices with GNU."""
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
    r = subprocess.run(args, cwd=cwd, capture_output=True, text=True, timeout=20)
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

    assert expected.split() == ["4.50", "20.00", "2.00"]

    for variant in [
        source.replace("    sd = callback(tmp(1:3),weight)", "    print *, callback(tmp(1:3),weight)\n    sd = 0.0"),
        source.replace("estimate = weight*callback", "estimate = 2.0*callback"),
        source.replace("callback(tmp(1:3),weight)", "callback(tmp(1:3:2),weight)"),
        source.replace("callback(tmp(1:3),weight)", "callback(tmp(1:3),2.0*weight)"),
    ]:
        assert variant != source
        case.write_text(variant)
        result = run([a.candidate.resolve(), "--check", case], cwd, good=False)
        assert "Backtrace" not in result.stderr, result.stderr
