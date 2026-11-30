"""Check declaration-only nested external signatures and the exact identity of imported TYPE."""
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
        ("type(row), intent(inout)", "type(missing), intent(inout)"),
        ("result(y)", "result(t)"),
        ("real :: y", "real :: missing"),
        ("print '(i4)', 79", "call stepper(1.0,1.0)"),
    ]:
        f.write_text(source.replace(old, new, 1))
        ff = run(a.candidate.resolve(), "--check", f)
        assert ff.returncode, (old, ff)
print("PASS imported TYPE and callbacks of callbacks in external declarations")
