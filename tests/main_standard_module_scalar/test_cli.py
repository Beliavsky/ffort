"""Check a scalar module destination among local standard-input destinations."""
import argparse
from pathlib import Path
import subprocess
import tempfile

p = argparse.ArgumentParser(description=__doc__)
p.add_argument("--candidate", required=True, type=Path)
p.add_argument("--gnu", required=True, type=Path)
a = p.parse_args()
source = Path(__file__).with_name("case.f90").read_text()

with tempfile.TemporaryDirectory() as cwd:
    case = Path(cwd) / "case.f90"
    exe = Path(cwd) / "gnu.exe"

    def run(*cmd, data=""):
        return subprocess.run(cmd, cwd=cwd, input=data, capture_output=True, text=True, timeout=25)

    case.write_text(source)
    built = run(a.gnu.resolve(), "-fcheck=all", case, "-o", exe)
    assert built.returncode == 0, built
    check = run(a.candidate.resolve(), "--check", case)
    assert check.returncode == 0, check
    for data in ("123 -1.25 2.50 7\n", "", "4\n"):
        actual = run(a.candidate.resolve(), case, data=data)
        reference = run(exe, data=data)
        assert actual.returncode == reference.returncode == 0 and actual.stdout == reference.stdout, (actual, reference)
    for changed in (
        source.replace("real :: shift", "real, target :: shift"),
        source.replace("before, shift, scale, after", "before, shift, shift, after", 1),
    ):
        case.write_text(changed)
        result = run(a.candidate.resolve(), "--check", case)
        assert result.returncode != 0 and "Backtrace" not in result.stderr, result
