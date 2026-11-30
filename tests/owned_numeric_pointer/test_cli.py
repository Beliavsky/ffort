"""Exclusive rank-one MAIN pointer backing, no escapes, zero-size state."""
import argparse
from pathlib import Path
import subprocess
import tempfile

p = argparse.ArgumentParser()
p.add_argument("--candidate", required=True, type=Path)
p.add_argument("--gnu", required=True, type=Path)
a = p.parse_args()
source = Path(__file__).with_name("case.f90").read_text()
with tempfile.TemporaryDirectory() as temp:
    work = Path(temp)
    file = work / "case.f90"
    def run(*args):
        return subprocess.run(args, cwd=work, capture_output=True, timeout=20)
    file.write_text(source)
    ref = work / "ref.exe"
    c = run(a.gnu.resolve(), "-std=f2018", "-fcheck=all", file, "-o", ref)
    assert not c.returncode, c
    g, f = run(ref), run(a.candidate.resolve(), file)
    assert not g.returncode and not f.returncode and g.stdout == f.stdout, (g, f)
    assert f.stdout.split() == [b"1.25", b"2.50", b"3000000000"], f
    for old, new, expected in [
        ("    p=[1.25,2.5]", "    print *,p(-2)", "uninitialized"),
        ("    p=[1.25,2.5]", "    nullify(p)", "owned"),
        ("    p=[1.25,2.5]", "    p=>p", "owned"),
        ("allocate(p(-2:n-4),stat=stat)", "allocate(p(1000001),stat=stat)\n    if(stat==0.or.associated(p)) error stop 8\n    stop", ""),
    ]:
        file.write_text(source.replace(old, new, 1))
        f = run(a.candidate.resolve(), file)
        if expected:
            assert f.returncode and expected in f.stderr.decode().lower(), (new, f)
        else:
            assert not f.returncode, (new, f)
print("PASS numeric pointer owner: GNU exact, zero length, STAT and negative ownership checks")
