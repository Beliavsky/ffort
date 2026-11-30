"""A local pointer can use an OPTIONAL TARGET snapshot only while it lives."""
import argparse
from pathlib import Path
import subprocess
import tempfile

p = argparse.ArgumentParser(description=__doc__)
p.add_argument("--candidate", required=True, type=Path)
p.add_argument("--gnu", required=True, type=Path)
a = p.parse_args()
ff, gnu = a.candidate.resolve(), a.gnu.resolve()
source = Path(__file__).with_name("case.f90").read_text()
with tempfile.TemporaryDirectory() as tmp:
    src, exe = Path(tmp)/"case.f90", Path(tmp)/"reference.exe"

    def run(*argv):
        return subprocess.run(argv, cwd=tmp, capture_output=True, text=True, timeout=35)

    src.write_text(source)
    built = run(gnu, "-std=f2018", "-fcheck=all", src, "-o", exe)
    assert built.returncode == 0, built
    g, f = run(exe), run(ff, src)
    assert g.returncode == f.returncode == 0 and g.stdout == f.stdout, (g, f)
    assert f.stdout.split() == ["20"], f
    for rhs in ("work(::2)", "(work)", "null()"):
        src.write_text(source.replace("view=>work", f"view=>{rhs}"))
        f = run(ff, "--check", src)
        assert f.returncode in (1, 2) and "Backtrace" not in f.stderr, f
    for changes, message in (
        (("view=>work", "view=>work\n            deallocate(view)"), "private owned"),
        (("view=>work", "allocate(view(n))\n            view=>work"), "replace associated"),
        (("n=size(data)", "n=size(data)\n        if (mode==0) view=>work"), "absent"),
        (("    call transform(forward,1,work)","    call transform(inverse,-1,work)"), "uninitialized"),
    ):
        bad = source.replace(*changes)
        src.write_text(bad)
        f = run(ff, src)
        assert f.returncode == 2 and message in f.stderr.lower() and "Backtrace" not in f.stderr, f
print("PASS optional complex TARGET snapshots, undefined input roles and lifetime guards")
