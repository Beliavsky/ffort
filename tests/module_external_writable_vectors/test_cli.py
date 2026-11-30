"""Explicit module interface enables unaliased whole OUT and INOUT vectors."""
import argparse
from pathlib import Path
import subprocess
import tempfile

p = argparse.ArgumentParser()
p.add_argument("--candidate", type=Path, required=True)
p.add_argument("--gnu", type=Path, required=True)
a = p.parse_args()
ff, gnu = a.candidate.resolve(), a.gnu.resolve()
source = Path(__file__).with_name("case.f90").read_text()

with tempfile.TemporaryDirectory() as dirname:
    wd = Path(dirname)
    src, exe = wd / "case.f90", wd / "gnu-reference.exe"

    def run(*argv):
        return subprocess.run(argv, cwd=wd, capture_output=True, text=True, timeout=30)

    src.write_text(source)
    c = run(gnu, "-std=f2018", "-fcheck=all", src, "-o", exe)
    assert c.returncode == 0, c
    f, g = run(ff, src), run(exe)
    assert f.returncode == g.returncode == 0 and f.stdout == g.stdout, (f, g)
    assert f.stdout.split() == ["12.0", "24.0", "24.0", "48.0"], f
    for actuals in ("state,state,values", "source(2:4:2),state,state",
                    "source(2:4:2),state(:),state", "source(2:4:2),state,values(1:2:2)",
                    "source(2:4:2),state,(values)", "source(2:4:2),state,9.0"):
        src.write_text(source.replace("source(2:4:2),state,values", actuals))
        denied = run(ff, "--check", src)
        assert denied.returncode == 1, denied
print("PASS explicit bound vectors with disjoint physical storage and reject overlapping owners, nonunit stride and expressions")
