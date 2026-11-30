"""Check that a direct numeric WHERE gather reads only its active indices."""
import argparse
from pathlib import Path
import subprocess
import tempfile

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("--candidate", required=True, type=Path)
parser.add_argument("--gnu", required=True, type=Path)
args = parser.parse_args()
ff, gnu = args.candidate.resolve(), args.gnu.resolve()
case = Path(__file__).with_name("case.f90").read_text()
with tempfile.TemporaryDirectory() as tmp:
    wd = Path(tmp)
    source, exe = wd / "example.f90", wd / "reference.exe"

    def run(*argv):
        return subprocess.run(argv, cwd=wd, capture_output=True, text=True, timeout=35)

    source.write_text(case)
    checked = run(gnu, "-std=f2018", "-fcheck=all", source, "-o", exe)
    assert checked.returncode == 0, checked
    a, b = run(ff, source), run(exe)
    assert a.returncode == b.returncode == 0 and a.stdout == b.stdout, (a,b)
    assert a.stdout.split() == ["11.0","-1.0","33.0","-1.0"], a
    for modified, diagnostic in (
        (case.replace("idx(1)=1", "idx(1)=5"), "out of bounds"),
        (case.replace("idx(1)=1", "idx(1)=4"), "uninitialized"),
        (case.replace("idx(1)=1", "! idx(1) undefined"), "uninitialized"),
        (case.replace("table(idx+0)", "table(idx(:2))"), "requires"),
        (case.replace("out=table(idx+0)", "out=table(idx+0)+1.0"), "requires"),
    ):
        source.write_text(modified)
        a = run(ff, source)
        assert a.returncode != 0 and diagnostic in a.stderr.lower() and "Backtrace" not in a.stderr, a
print("PASS masked vector gather ignores inactive invalid/undefined cells, and checks active cells")
