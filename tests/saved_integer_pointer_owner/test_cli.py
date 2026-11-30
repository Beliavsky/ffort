"""Saved integer pointer storage outlives any one module subroutine."""
import argparse
from pathlib import Path
import subprocess
import tempfile

p = argparse.ArgumentParser(description=__doc__)
p.add_argument("--candidate", type=Path, required=True)
p.add_argument("--gnu", type=Path, required=True)
a = p.parse_args()
ff, gnu = a.candidate.resolve(), a.gnu.resolve()
src = Path(__file__).with_name("case.f90").read_text()
with tempfile.TemporaryDirectory() as tmp:
    f, exe = Path(tmp)/"test.f90", Path(tmp)/"reference"

    def run(*args):
        return subprocess.run(args, cwd=tmp, capture_output=True, text=True, timeout=40)

    f.write_text(src)
    built = run(gnu, "-std=f2018", "-fcheck=all", f, "-o", exe)
    assert built.returncode == 0, built
    g, r = run(exe), run(ff, f)
    assert g.returncode == r.returncode == 0 and g.stdout == r.stdout, (g, r)
    assert r.stdout.split() == ["7", "22"], r
    for statement, detail in (
        ("allocate(matrix(0:n-1,2:3))\n        allocate(matrix(3,3))", "already allocated"),
        ("deallocate(matrix)", "not allocated"),
        ("matrix=1", "disassociated"),
    ):
        changed = src.replace("allocate(matrix(0:n-1,2:3))", statement, 1)
        f.write_text(changed)
        r = run(ff, f)
        assert r.returncode == 2 and "Backtrace" not in r.stderr, r
    f.write_text(src.replace("matrix=3", "matrix=>matrix", 1))
    r = run(ff, "--check", f)
    assert r.returncode == 1 and "requires a contiguous column view" in r.stderr, r
print("PASS execution-owned INTEGER pointers, sibling calls, empty lane and rebinding guards")
