"""Check named complex assumed-shape calls and owned matrix forwarding."""
import argparse
from pathlib import Path
import subprocess
import tempfile

p = argparse.ArgumentParser(description=__doc__)
p.add_argument("--candidate", required=True, type=Path)
p.add_argument("--gnu", required=True, type=Path)
a = p.parse_args()
ff, gnu = a.candidate.resolve(), a.gnu.resolve()
case = Path(__file__).with_name("case.f90").read_text()
with tempfile.TemporaryDirectory() as tmp:
    wd = Path(tmp)
    f, exe = wd/"case.f90", wd/"reference.exe"
    def run(*argv):
        return subprocess.run(argv, cwd=wd, capture_output=True, text=True, timeout=35)
    f.write_text(case)
    build = run(gnu, "-std=f2018", "-fcheck=all", f, "-o", exe)
    assert build.returncode == 0, build
    x,y = run(ff,f),run(exe)
    assert x.returncode == y.returncode == 0 and x.stdout == y.stdout, (x,y)
    assert x.stdout.split() == ["3.0","1.0","6.0","1.0"], x
    for bad in (
        case.replace("call stage(a=a)", "call stage(a=a(:,:))"),
        case.replace("complex(8), allocatable :: a(:,:)", "complex(8), allocatable, target :: a(:,:)"),
    ):
        f.write_text(bad)
        denied = run(ff, "--check", f)
        assert denied.returncode == 1 and "Backtrace" not in denied.stderr, denied
    # A direct interface-only module is allowed as a bare import too;
    # ownership and exact generic dispatch requirements remain identical.
    f.write_text(case.replace("    use interfaces, only: stage", "    use interfaces", 1))
    bare = run(ff, f)
    assert bare.returncode == 0 and bare.stdout == y.stdout, bare
    f.write_text(case.replace("    allocate(a(2,2))\n    a=reshape(x,[2,2])\n    call stage(a)", "    call stage(a)", 1))
    failed = run(ff,f)
    assert failed.returncode != 0 and ("allocat" in failed.stderr.lower() or "array" in failed.stderr.lower()), failed
print("PASS COMPLEX(4/8) exact external descriptors, owned local forwarding and ownership guards")
