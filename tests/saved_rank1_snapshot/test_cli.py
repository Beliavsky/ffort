"""Compare cold and warm saved INOUT data with GNU and reject unsafe reads."""
import argparse
import pathlib
import subprocess
import tempfile

p = argparse.ArgumentParser()
p.add_argument("--candidate", required=True, type=pathlib.Path)
p.add_argument("--gnu", required=True, type=pathlib.Path)
a = p.parse_args()
source = pathlib.Path(__file__).with_name("cold.f90").read_text()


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

    for variant, error in [
        (source.replace("+ column(1)", "+ column(2)"), "uninitialized"),
        (source.replace("scratch(:3)", "scratch(4)"), "uninitialized"),
        (source.replace("adjust(basis,scratch", "adjust(scratch,scratch"), "overlapping"),
        (source.replace("grid(:,1))", "grid(:,3))"), "out of bounds"),
        (source.replace("grid(:,1))", "grid(1:5,1))"), "writable procedure actual"),
    ]:
        assert variant != source
        case.write_text(variant)
        assert error in run([a.candidate.resolve(), case], cwd, good=False).stderr.lower()
