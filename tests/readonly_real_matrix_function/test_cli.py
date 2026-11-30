"""Two noncontiguous readonly rows reach a function without altering their owners."""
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
    src, exe = tmp / "rows.f90", tmp / "native"

    def run(*args):
        return subprocess.run(args, cwd=tmp, capture_output=True, text=True, timeout=35)

    src.write_text(source)
    compiled = run(gnu, "-std=f2018", "-fcheck=all", src, "-o", exe)
    assert compiled.returncode == 0, compiled
    g, f = run(exe), run(ff, src)
    assert g.returncode == f.returncode == 0 and f.stdout == g.stdout == "   312.0     5.0     8.0\n", (g, f)

    for wrong in (
        source.replace("    row_score=first", "    print *, 527\n    row_score=first"),
        source.replace("    integer :: i\n", "    integer, save :: i\n"),
        source.replace("second(j,:),x", "second(1,:),x"),
    ):
        src.write_text(wrong)
        r = run(ff, "--check", src)
        assert r.returncode != 0 and r.stdout == "", r

    for wrong, error in (
        (source.replace("xs(3),aa", "xs(4),aa").replace("0.0,2.0,4.0]", "0.0,2.0,4.0,6.0]"),
         "interpolation input extents differ"),
        (source.replace("ys(2),xs", "ys(3),xs").replace("ys=[1.0,2.0]", "ys=[1.0,2.0,3.0]"),
         "out of bounds"),
        (source.replace("    f=surface_score", "    print *,surface_score"),
         "result assignment outside i/o"),
    ):
        src.write_text(wrong)
        r = run(ff, src)
        assert r.returncode != 0 and not r.stdout and error in r.stderr.lower(), r
