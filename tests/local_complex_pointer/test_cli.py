"""A local complex pointer owns temporary storage for its invocation."""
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
    f, exe = Path(tmp)/"case.f90", Path(tmp)/"ref.exe"

    def run(*argv):
        return subprocess.run(argv, cwd=tmp, capture_output=True, text=True, timeout=35)

    f.write_text(source)
    built = run(gnu, "-std=f2018", "-fcheck=all", f, "-o", exe)
    assert built.returncode == 0, built
    g, r = run(exe), run(ff, f)
    assert g.returncode == r.returncode == 0 and g.stdout == r.stdout, (g, r)
    assert r.stdout.split() == ["12", "6"], r

    for bad in (
        source.replace("pointer :: work(:)", "pointer,save :: work(:)"),
        source.replace("pointer :: work(:)", "pointer :: work(:,:)"),
        source.replace("allocate(work(-1:n-2))", "work=>null()"),
        source.replace("deallocate(work)", "nullify(work)"),
    ):
        f.write_text(bad)
        r = run(ff, "--check", f)
        assert r.returncode in (1, 2) and "Backtrace" not in r.stderr, r
    for stmt in ("deallocate(work)", "result=int(sum(real(work)))"):
        bad = source.replace("allocate(work(-1:n-2))", stmt+"\n        allocate(work(-1:n-2))", 1)
        f.write_text(bad)
        r = run(ff, f)
        assert r.returncode == 2 and "Backtrace" not in r.stderr, r
print("PASS private COMPLEX pointer allocation, lower bounds, empty backing and lifecycle guards")
