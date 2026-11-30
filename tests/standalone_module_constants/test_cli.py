"""Standalone external USE imports data independently of MAIN."""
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
    root = Path(dirname)
    path = root / "scale.f90"
    def run(*argv):
        return subprocess.run(argv, cwd=root, capture_output=True, text=True, timeout=20)
    for text in (source, source.replace("use model_constants", "use model_constants, only: wide, factor")):
        path.write_text(text)
        c = run(gnu, "-std=f2018", "-fcheck=all", path, "-o", "gnu-output")
        assert c.returncode == 0, c
        f, g = run(ff, path), run("./gnu-output")
        assert f.returncode == g.returncode == 0 and f.stdout == g.stdout, (f, g)
        assert f.stdout.split() == ["2.00"], f
    for old, new in [
        ("use model_constants", "use model_constants, only: wide"),
        ("use model_constants", "use model_constants, only: wide, renamed => factor"),
        ("use model_constants", "use model_constants, only: wide, factor\n    use model_constants"),
        ("real(wide), parameter :: factor", "real(wide) :: factor"),
        ("    output=factor*input", "    real(wide) :: factor\n    factor=3\n    output=factor*input"),
        ("    output=factor*input", "    type(opaque) :: instance\n    output=factor*input"),
        ("    output=factor*input", "    factor=4.0_wide\n    output=factor*input"),
        ("    use model_constants\n", ""),
    ]:
        path.write_text(source.replace(old, new, 1))
        f = run(ff, "--check", path)
        assert f.returncode != 0, (old, new, f)
print("PASS external bare and ONLY constant imports, mutability and collision guards")
