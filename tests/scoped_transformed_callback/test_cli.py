"""The contained wrapper uses only its current stage's checked callback and bounds."""
import argparse
from pathlib import Path
import subprocess
import tempfile

p = argparse.ArgumentParser(description=__doc__)
p.add_argument("--candidate", type=Path, required=True)
p.add_argument("--gnu", type=Path, required=True)
a = p.parse_args()
ff, gnu = a.candidate.resolve(), a.gnu.resolve()
suite = Path(__file__).parent
source = (suite / "witness.f90").read_text()

with tempfile.TemporaryDirectory() as d:
    tmp = Path(d)
    src, exe = tmp / "sample.f90", tmp / "gnu"

    def run(*args):
        return subprocess.run(args, cwd=tmp, capture_output=True, text=True, timeout=45)

    for text, expected in (
        (source, [5.0, 16.0, 28.0, 11.0, 5.0]),
        ((suite / "scalar_pair.f90").read_text(), [285.5]),
        ((suite / "implicit_main.f90").read_text(), [16.0, 40.0, 52.0]),
    ):
        src.write_text(text)
        b = run(gnu, "-std=f2018", "-pedantic-errors", "-fcheck=all", src, "-o", exe)
        assert b.returncode == 0, b
        g, f = run(exe), run(ff, src)
        assert g.returncode == f.returncode == 0 and f.stdout == g.stdout, (g, f)
        assert [float(x) for x in f.stdout.splitlines()] == expected, f

    for text in (
        source.replace("        transform=map", "        print *, 91\n        transform=map"),
        source.replace("        transform=map", "        value=0.0\n        transform=map"),
        source.replace("map(hi+values**2)/(1.0+values)", "map(values)*map(values)"),
        source.replace("map(hi+values**2)", "map(value+values**2)"),
        source.replace("        transform=map", "        real, save :: stale=2.0\n        transform=map"),
        (suite / "scalar_pair.f90").read_text().replace("point,summarize,delta)", "point,summarize,summarize)"),
    ):
        src.write_text(text)
        r = run(ff, "--check", src)
        assert r.returncode == 1 and not r.stdout, r
