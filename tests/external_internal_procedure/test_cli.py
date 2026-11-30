"""An external routine owns its own CONTAINS, local values, and imports."""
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
    path, exe = wd / "case.f90", wd / "gnu-reference.exe"

    def run(*argv):
        return subprocess.run(argv, cwd=wd, capture_output=True, text=True, timeout=30)

    path.write_text(source)
    c = run(gnu, "-std=f2018", "-fcheck=all", path, "-o", exe)
    assert c.returncode == 0, c
    f, g = run(ff, path), run(exe)
    assert f.returncode == g.returncode == 0 and f.stdout == g.stdout == " 6.0\n", (f, g)
    mixed = Path(__file__).with_name("complex-kind.f90").read_text()
    for literal in ("1.0", "1.0d0"):
        typed = mixed.replace("kind((1.0,1.0))", f"kind(({literal},1))")
        typed = typed.replace("cmplx(2.0,3.0)", "cmplx(2.0,3.0,kind=ck)")
        path.write_text(typed)
        c = run(gnu, "-std=f2018", "-fcheck=all", path, "-o", exe)
        assert c.returncode == 0, c
        f, g = run(ff, path), run(exe)
        assert f.returncode == g.returncode == 0 and f.stdout == g.stdout == " 4.0\n", (f, g)
    for bad in (
        source.replace("    call outer(1.5,result)", "    result=inner(1.5)"),
        source.replace("        inner=y*scale", "        inner=y*not_in_host")
              .replace("    real :: result", "    real, parameter :: not_in_host=4\n    real :: result"),
        source.replace("        inner=y*scale", "        inner=y*hidden")
              .replace("program run_contained\n", "module separate\nreal, parameter :: hidden=4\nend module\n"
                       "program run_contained\n    use separate, only: hidden\n"),
    ):
        path.write_text(bad)
        assert run(ff,"--check",path).returncode != 0
print("PASS external CONTAINS function with captured scalar and host-imported kind; private host and no MAIN imports")
