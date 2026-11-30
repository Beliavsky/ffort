"""A checked SUM consumes a callback vector exactly once per assignment."""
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
    src, exe = tmp / "samples.f90", tmp / "gnu"

    def run(*args):
        return subprocess.run(args, cwd=tmp, capture_output=True, text=True, timeout=35)

    for text, expected in (
        (source, "   16.0\n   40.0\n   52.0\n"),
        (source.replace("sequence(lo,1.0,level)", "sequence(lo,1.0,0)"), "   16.0\n   40.0\n   40.0\n"),
    ):
        src.write_text(text)
        b = run(gnu, "-std=f2018", "-fcheck=all", src, "-o", exe)
        assert b.returncode == 0, b
        g, f = run(exe), run(ff, src)
        assert g.returncode == f.returncode == 0 and f.stdout == g.stdout == expected, (g, f)

    for text in (
        source.replace("        do j=1,n", "        print *, 176\n        do j=1,n"),
        source.replace("integer :: j", "integer, save :: j"),
        source.replace("value=value+2.0*sum(map(samples))",
                       "value=sum(map(samples))+sum(map(samples))"),
        source.replace("        value=value+2.0*sum(map(samples))",
                       "        print *, sum(map(samples))"),
        source.replace("    double_points=2.0*x", "    print *, 921\n    double_points=2.0*x"),
    ):
        src.write_text(text)
        r = run(ff, "--check", src)
        assert r.returncode != 0 and not r.stdout, r
