"""Check declaration-only arithmetic extents without evaluating the arrays."""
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
        return subprocess.run(argv, cwd=tmp, capture_output=True, timeout=35)

    f.write_text(source)
    result = run(a.gnu.resolve(), "-std=f2018", "-fcheck=all", f, "-o", ref)
    assert not result.returncode, result
    g, ff = run(ref), run(a.candidate.resolve(), f)
    assert not g.returncode and not ff.returncode and g.stdout == ff.stdout, (g, ff)
    for old, new in [
        ("size(g,1)", "size(g,3)"),
        ("left+right+1", "left**right"),
        ("integer, intent(in) :: left, right", "integer, optional, intent(in) :: left, right"),
        ("left+right+1", "left+right+1+1+1+1+1+1"),
        ("dimension(left+right+1)", "dimension(left+unknown+1)"),
    ]:
        f.write_text(source.replace(old, new, 1))
        ff = run(a.candidate.resolve(), "--check", f)
        assert ff.returncode, (old, ff)
print("PASS arithmetic and SIZE(dim) in unbound external prototype extents")
