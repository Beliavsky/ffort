"""Compare checked host updates by an ordinary contained REAL function."""
import argparse
import re
from pathlib import Path
import subprocess
import tempfile

parser = argparse.ArgumentParser()
parser.add_argument("--candidate", type=Path, required=True)
parser.add_argument("--gnu", type=Path, required=True)
args = parser.parse_args()
case = Path(__file__).with_name("case.f90").read_text()


def run(argv, wd, ok=True):
    proc = subprocess.run(argv, cwd=wd, capture_output=True, text=True, timeout=30)
    assert (proc.returncode == 0) == ok, (argv, proc.returncode, proc.stdout, proc.stderr)
    assert "Backtrace" not in proc.stderr, proc.stderr
    return proc.stdout


with tempfile.TemporaryDirectory() as wd:
    src = Path(wd) / "witness.f90"
    gnu, candidate = args.gnu.resolve(), args.candidate.resolve()
    ref = Path(wd) / "reference"
    case64 = re.sub(r"(?<![\w.])([0-9]+\.[0-9]+)(?![\w.])", r"\1_8", case)
    case64 = re.sub(r"\breal\b", "real(8)", case64)
    for text, values in [
        (case, ["15.00", "39.00"]),
        (case.replace("sum(point) < 20.0", "sum(point) < 10.0"), ["15.00", "22.00"]),
        (case64, ["15.00", "39.00"]),
    ]:
        src.write_text(text)
        run([gnu, "-fcheck=all", "-ffpe-trap=invalid,zero,overflow", src, "-o", ref], wd)
        expected = run([ref], wd)
        assert expected.split() == values
        run([candidate, "--check", src], wd)
        assert run([candidate, src], wd) == expected

    for text in [
        case.replace("local = try_point(2.0)", "local = 1.0 + try_point(2.0)"),
        case.replace("local = try_point(2.0)", "print *, try_point(2.0)"),
        case.replace("local = try_point(2.0)", "local = try_point(local)"),
        case.replace("scratch(:) = scratch(:)", "scratch(1:3) = scratch(:)"),
        case.replace("real function try_point", "pure real function try_point", 1),
        case.replace("real :: scratch(3), p(2,3), y(2)", "real, target :: scratch(3), p(2,3), y(2)"),
    ]:
        assert text != case
        src.write_text(text)
        run([candidate, "--check", src], wd, ok=False)
