"""A cached array result retains the standalone scope's exact generic."""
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
    assert f.returncode == g.returncode == 0 and f.stdout == g.stdout == "12\n", (f, g)
    for bad in (
        source.replace("sum(stretch(a))", "sum(stretched_integers(a))"),
        source.replace("    use scales, only: stretch\n", ""),
    ):
        src.write_text(bad)
        assert run(ff, "--check", src).returncode == 1
print("PASS cached array return through the exact standalone generic identity")
