"""Bounds and read/write effects of scoped explicit-shape vector reductions."""
import argparse
import math
from pathlib import Path
import subprocess
import tempfile

p = argparse.ArgumentParser()
p.add_argument("--candidate", required=True)
p.add_argument("--gnu", required=True)
args = p.parse_args()
data = Path(__file__).with_name("normalize.f90").read_text()


def run(*cmd):
    return subprocess.run(cmd, text=True, capture_output=True, timeout=60)


with tempfile.TemporaryDirectory() as tmp:
    case = Path(tmp) / "norm.f90"
    exe = Path(tmp) / "reference"
    for name, source in [
        ("normal", data),
        ("stop", data.replace("call normalize(2, x, result)", "call normalize(1, x, result)", 1)),
    ]:
        case.write_text(source)
        build = run(args.gnu, "-std=f2018", "-fcheck=all", str(case), "-o", str(exe))
        assert build.returncode == 0, build
        ref, actual = run(str(exe)), run(args.candidate, str(case))
        if name == "normal":
            assert ref.returncode == actual.returncode == 0, (ref, actual)
            a, b = list(map(float, ref.stdout.split())), list(map(float, actual.stdout.split()))
            assert len(a) == len(b) == 3 and all(math.isclose(x,y,rel_tol=1e-13,abs_tol=1e-13) for x,y in zip(a,b))
        else:
            assert ref.returncode == actual.returncode == 1, (ref, actual)
            assert ref.stdout.strip() == actual.stdout.strip() == "Need at least two coordinates."
    for name, source in [
        ("alias", data.replace("normalize(2, x, result)", "normalize(2, x, x)", 1)),
        ("value as output", data.replace("normalize(2, x, result)", "normalize(2, x, (result))", 1)),
        ("writes input", data.replace("    magnitude = sqrt", "    a(1)=0d0\n    magnitude = sqrt", 1)),
        ("oversized", data.replace("normalize(2, x, result)", "normalize(4, x, result)", 1)),
    ]:
        case.write_text(source)
        actual = run(args.candidate, str(case))
        assert actual.returncode != 0, (name, actual)
        if name == "oversized":
            assert "fewer elements" in actual.stderr + actual.stdout, actual
