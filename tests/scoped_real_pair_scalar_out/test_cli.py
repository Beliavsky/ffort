"""Two local output scalars, including a checked private vector cell."""
import argparse
from pathlib import Path
import subprocess
import tempfile

p = argparse.ArgumentParser(description=__doc__)
p.add_argument("--candidate", type=Path, required=True)
p.add_argument("--gnu", type=Path, required=True)
a = p.parse_args()
ff, gnu = a.candidate.resolve(), a.gnu.resolve()
source = Path(__file__).with_name("witness.f90").read_text()
with tempfile.TemporaryDirectory() as d:
    tmp = Path(d)
    src, exe = tmp / "pair.f90", tmp / "gnu"

    def run(*args):
        return subprocess.run(args, cwd=tmp, capture_output=True, text=True, timeout=35)

    src.write_text(source)
    b = run(gnu, "-std=f2018", "-fcheck=all", src, "-o", exe)
    assert b.returncode == 0, b
    g, f = run(exe), run(ff, src)
    assert g.returncode == f.returncode == 0 and f.stdout == g.stdout == "    426.5    -18.0\n", (g, f)

    for text in (
        source.replace("scratch(cell),delta", "delta,delta"),
        source.replace("scratch(cell),delta", "79.0,delta"),
        source.replace("    real :: scratch", "    real, target :: scratch"),
    ):
        src.write_text(text)
        r = run(ff, "--check", src)
        assert r.returncode != 0 and not r.stdout, r

    for text, diagnostic in (
        (source.replace("height(2:4),point", "height(2:3),point"), "pair input extents differ"),
        (source.replace("    cell=2", "    cell=6"), "out of bounds"),
    ):
        src.write_text(text)
        r = run(ff, src)
        assert r.returncode != 0 and not r.stdout and diagnostic in r.stderr.lower(), r
