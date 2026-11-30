"""Pure scalar arithmetic intrinsics do not make omitted INTENT writable."""
import argparse
from pathlib import Path
import subprocess
import tempfile

p = argparse.ArgumentParser()
p.add_argument("--candidate", type=Path, required=True)
p.add_argument("--gnu", type=Path, required=True)
a = p.parse_args()
ff, gnu = a.candidate.resolve(), a.gnu.resolve()
source = Path(__file__).with_name("case.f90").read_text()

with tempfile.TemporaryDirectory() as dirname:
    wd = Path(dirname)
    src, exe = wd / "case.f90", wd / "gnu-reference.exe"

    def run(*argv):
        return subprocess.run(argv, cwd=wd, capture_output=True, text=True, timeout=30)

    src.write_text(source)
    c = run(gnu, "-std=f2018", "-fcheck=all", src, "-o", exe)
    assert c.returncode == 0, c
    f, g = run(ff, src), run(exe)
    assert f.returncode == g.returncode == 0 and f.stdout == g.stdout == " 3.00\n", (f, g)
    array_case = source.replace("    real :: answer", "    real :: answer, v(1), m(1,1), t(1,1,1)")
    array_case = array_case.replace(
        "    answer=transform(0.0)",
        "    v=0.0; m=0.0; t=0.0\n"
        "    answer=transform(v(1))+transform(m(1,1))+transform(t(1,1,1))",
    )
    src.write_text(array_case)
    c = run(gnu, "-std=f2018", "-fcheck=all", src, "-o", exe)
    assert c.returncode == 0, c
    f, g = run(ff, src), run(exe)
    assert f.returncode == g.returncode == 0 and f.stdout == g.stdout == " 9.00\n", (f, g)
    for new in ("x=x+1.0", "call random_number(x)", "print *,x"):
        src.write_text(source.replace("        transform=", f"        {new}\n        transform=", 1))
        denied = run(ff, "--check", src)
        assert denied.returncode != 0, denied
print("PASS omitted INTENT, readonly scalar built-in arithmetic, and no writes")
