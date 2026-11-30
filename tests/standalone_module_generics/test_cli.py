"""Procedure-local USE of an overloaded generic with private specifics."""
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

with tempfile.TemporaryDirectory() as directory:
    wd = Path(directory)
    src, exe = wd / "example.f90", wd / "gnu-reference.exe"

    def run(*argv):
        return subprocess.run(argv, cwd=wd, capture_output=True, text=True, timeout=30)

    src.write_text(source)
    build = run(gnu, "-std=f2018", "-fcheck=all", src, "-o", exe)
    assert build.returncode == 0, build
    f, g = run(ff, src), run(exe)
    assert f.returncode == g.returncode == 0 and f.stdout == g.stdout == "19\n", (f, g)
    for bad in (
        source.replace("use model_math, only: transformed", "use model_math, only: from_integer"),
        source.replace("= transformed(x)", "= from_integer(x)"),
        source.replace("= transformed(x)", "= transformed(.true.)"),
        source.replace("    use model_math, only: transformed\n", "")
              .replace("program run_generic\n", "program run_generic\n    use model_math, only: transformed\n"),
        source.replace("    calculate =", "    integer :: transformed\n    calculate ="),
    ):
        src.write_text(bad)
        denied = run(ff, "--check", src)
        assert denied.returncode == 1, denied
print("PASS procedure-local overload resolution and private specific, type and scope guards")
