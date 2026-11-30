"""Private pointer resizing moves the previous target into the callee."""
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
    assert f.stdout.split() == [b"19.0"], f
    for old, new, expected in [
        ("    p=>grow(p,3)", "    print *,size(grow(p,3))", "direct validated pointer association"),
        ("        deallocate(p)", "        return", "must deallocate"),
        ("    p=[1.,2.,3.]", "    p(1:2)=[1.,2.]", "uninitialized"),
        ("    nullify(p)\n", "", "association is undefined"),
        ("    nullify(p)", "    p=>ordinary", "private owned"),
        ("    q=>grow(p,2)", "    allocate(q(2))\n    q=>grow(p,2)", "deallocate"),
    ]:
        case = source.replace(old, new, 1)
        if new == "    p=>ordinary":
            case = case.replace("    integer :: status", "    integer :: status\n    real, target :: ordinary(3)")
        file.write_text(case)
        f = run(a.candidate.resolve(), file)
        assert f.returncode and expected in f.stderr.decode().lower(), (new, f)
print("PASS rank-one resize: GNU exact, disassociation, guarded ownership and allocation flags")
