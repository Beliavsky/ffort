"""Persistent rank-one integer views share a module matrix without escaping."""
import argparse
from pathlib import Path
import subprocess
import tempfile

p = argparse.ArgumentParser(description=__doc__)
p.add_argument("--candidate", type=Path, required=True)
p.add_argument("--gnu", type=Path, required=True)
a = p.parse_args()
ff, gnu = a.candidate.resolve(), a.gnu.resolve()
source = Path(__file__).with_name("case.f90").read_text()
with tempfile.TemporaryDirectory() as tmp:
    path, exe = Path(tmp)/"source.f90", Path(tmp)/"ref"

    def run(*args):
        return subprocess.run(args, cwd=tmp, capture_output=True, text=True, timeout=40)

    path.write_text(source)
    built = run(gnu, "-std=f2018", "-fcheck=all", path, "-o", exe)
    assert built.returncode == 0, built
    g, f = run(exe), run(ff, path)
    assert g.returncode == f.returncode == 0 and g.stdout == f.stdout, (g, f)
    assert f.stdout.split() == ["13", "67"], f
    variants = (
        ("first=>table(2:,1)", "first=>table(2::2,1)", "--check", "contiguous"),
        ("first=>table(2:,1)", "first=>table(2:,3)", "", "bound"),
        ("deallocate(table)", "deallocate(first)", "", "storage"),
        ("deallocate(table)", "nullify(table)", "", "cannot NULLIFY"),
        ("nullify(first)", "first=1", "", "not live"),
        ("deallocate(table)", "deallocate(table)\n        allocate(table(4,2))\n        first=1", "", "not live"),
        ("first=>table(2:,1)", "allocate(first(n))\n        first=>table(2:,1)", "", "replacement"),
    )
    for old, new, mode, detail in variants:
        path.write_text(source.replace(old, new, 1))
        f = run(ff, *([mode] if mode else []), path)
        assert f.returncode == (1 if mode else 2) and detail.lower() in f.stderr.lower() and "Backtrace" not in f.stderr, f
print("PASS saved module column views, empty sections, and lifetime/ownership guards")
