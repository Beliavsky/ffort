"""Fresh numeric pointer function results: transfer rather than copied array value."""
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
    assert f.stdout.split() == [b"7.00", b"4000000001"], f
    for old, new, expected in [
        ("p=>build(-2,0)", "p=build(-2,0)", "pointer function result"),
        ("p=>build(-2,0)", "p=>(build(-2,0))", "pointer result"),
        ("    p=[1.0,2.0,4.0]", "    print *,p(-2)", "uninitialized"),
        ("    p=[1.0,2.0,4.0]", "    p=>build(1,3)", "deallocate"),
        ("        allocate(r(lower:upper))", "        return", "not allocated"),
        ("        allocate(r(lower:upper))", "        allocate(r(1000001))", "element limit"),
        ("    p=>build(-2,0)", "    allocate(p(600000))\n    q=>next(500000)", "element limit"),
    ]:
        file.write_text(source.replace(old, new, 1))
        f = run(a.candidate.resolve(), file)
        assert f.returncode and expected in f.stderr.decode().lower(), (new, f)
print("PASS rank-one numeric pointer result transfer, flags, bounds and invalid ownership checks")
