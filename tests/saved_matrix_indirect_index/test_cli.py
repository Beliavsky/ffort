"""Compare stored scalar indices into saved matrices with gfortran."""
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

    for mutant, error in [
        (source.replace("indices(2) = 2", "indices(2) = 5"), "out of bounds"),
        (source.replace("indices(2) = 2", ""), "uninitialized"),
    ]:
        assert mutant != source
        case.write_text(mutant)
        status = run([a.candidate.resolve(), case], cwd, good=False)
        assert error in status.stderr.lower() and "Backtrace" not in status.stderr, status
