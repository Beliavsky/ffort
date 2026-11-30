"""Validate RECURSIVE and named RESULT without allowing recursive dispatch."""
import argparse
from pathlib import Path
import subprocess
import tempfile

p = argparse.ArgumentParser(description=__doc__)
p.add_argument("--candidate", required=True, type=Path)
p.add_argument("--gnu", required=True, type=Path)
a = p.parse_args()
source = Path(__file__).with_name("case.f90").read_text()
with tempfile.TemporaryDirectory() as tmp:
    f = Path(tmp) / "case.f90"
    ref = Path(tmp) / "reference"

    def run(*argv):
        return subprocess.run(argv, cwd=tmp, capture_output=True, timeout=30)

    f.write_text(source)
    build = run(a.gnu.resolve(), "-std=f2018", "-fcheck=all", f, "-o", ref)
    assert not build.returncode, build
    g, ff = run(ref), run(a.candidate.resolve(), f)
    assert not g.returncode and not ff.returncode and g.stdout == ff.stdout, (g, ff)
    for old, new, diag in [
        ("result(answer)", "result(grid)", None),
        (":: answer", ":: interp_grid", None),
        ("subroutine build(points, order)", "subroutine build(points, order) result(p)", None),
        ("print '(i4)', 63", "print *, interpolate([1.0])", b"No supported bundled implementation"),
    ]:
        f.write_text(source.replace(old, new))
        ff = run(a.candidate.resolve(), "--check", f)
        assert ff.returncode and (not diag or diag in ff.stderr), (old, ff)
print("PASS RECURSIVE and named RESULT external declarations")
