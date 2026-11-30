"""Procedure-private rank-two REAL allocation and its column data persist."""
import argparse
from pathlib import Path
import subprocess
import tempfile

p = argparse.ArgumentParser(description=__doc__)
p.add_argument("--candidate", required=True, type=Path)
p.add_argument("--gnu", required=True, type=Path)
a = p.parse_args()
ff, gnu = a.candidate.resolve(), a.gnu.resolve()
case = Path(__file__).with_name("case.f90").resolve()
with tempfile.TemporaryDirectory() as tmp:
    exe = Path(tmp) / "ref.exe"

    def run(*argv):
        return subprocess.run(argv, cwd=tmp, capture_output=True, text=True, timeout=35)

    built = run(gnu, "-std=f2018", "-fcheck=all", case, "-o", exe)
    assert built.returncode == 0, built
    got, expected = run(ff, case), run(exe)
    assert got.returncode == expected.returncode == 0 and got.stdout == expected.stdout, (got, expected)
    assert got.stdout.split() == ["18", "12", "16", "0", "0", "3"], got
print("PASS rank-two saved REAL storage, column updates, zero first extent and resizing")
