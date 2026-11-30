"""WHERE parent-stream parsing within counted DO and DO WHILE."""
import argparse
from pathlib import Path
import subprocess
import tempfile

p = argparse.ArgumentParser()
p.add_argument("--candidate", type=Path, required=True)
p.add_argument("--gnu", type=Path, required=True)
a = p.parse_args()
ff, gnu = a.candidate.resolve(), a.gnu.resolve()
source = Path(__file__).with_name("case.f90").resolve()

with tempfile.TemporaryDirectory() as dirname:
    wd = Path(dirname)
    exe = wd / "gnu-reference.exe"

    def run(*argv):
        return subprocess.run(argv, cwd=wd, capture_output=True, text=True, timeout=30)

    c = run(gnu, "-std=f2018", "-fcheck=all", source, "-o", exe)
    assert c.returncode == 0, c
    f, g = run(ff, source), run(exe)
    assert f.returncode == g.returncode == 0 and f.stdout == g.stdout == "  5  0  7\n", (f, g)
print("PASS WHERE/ELSEWHERE bodies retain their correct parents in counted and DO WHILE loops")
