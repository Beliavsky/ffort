"""Checked writable scalar function result stores into rank-two and rank-three arrays."""
import argparse
from pathlib import Path
import subprocess
import tempfile

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("--candidate", type=Path, required=True)
parser.add_argument("--gnu", type=Path, required=True)
args = parser.parse_args()
exe, gnu = args.candidate.resolve(), args.gnu.resolve()
source = Path(__file__).with_name("witness.f90").read_text(encoding="ascii")
with tempfile.TemporaryDirectory() as wd:
    p = Path(wd, "elements.f90")

    def run(*cmd):
        return subprocess.run(cmd, cwd=wd, text=True, capture_output=True, timeout=30)

    p.write_text(source, encoding="ascii")
    ref = Path(wd, "reference")
    built = run(gnu, "-std=f2018", "-fcheck=all", p, "-o", ref)
    assert built.returncode == 0, built
    g, f = run(ref), run(exe, p)
    assert g.returncode == f.returncode == 0 and g.stdout == f.stdout, (g, f)
    assert f.stdout.split() == ["2.0", "2.5", "3.0", "3.5", "4.0", "9.0", "9.0", "4.5", "9"], f

    offset_source = source.replace("x(i,j)=next_value", "x((i+1)-1,j+0)=next_value")
    p.write_text(offset_source, encoding="ascii")
    f = run(exe, p)
    assert f.returncode == 0 and not f.stderr and f.stdout == g.stdout, f

    for wrong in ("x(seed,j)", "x(i,seed)", "x(i+seed,j)", "x(i,j+seed)"):
        p.write_text(source.replace("x(i,j)=next_value", wrong + "=next_value"), encoding="ascii")
        f = run(exe, "--check", p)
        assert f.returncode != 0 and f.stderr and not f.stdout, (wrong, f)

    for wrong in ("y(seed,1,l)", "y(2,seed,l)", "y(2,1,seed)"):
        p.write_text(source.replace("y(2,1,l)=next_value", wrong + "=next_value"), encoding="ascii")
        f = run(exe, "--check", p)
        assert f.returncode != 0 and f.stderr and not f.stdout, (wrong, f)

    for wrong in ("y(3,1,l)", "y(2,2,l)", "y(2,1,0)"):
        changed = source.replace("y(2,1,l)=next_value", "seed=2147483647\n    " + wrong + "=next_value")
        p.write_text(changed, encoding="ascii")
        f = run(exe, p)
        assert f.returncode != 0 and "out of bounds" in f.stderr and not f.stdout, (wrong, f)

    changed = source.replace("real :: x(-1:0,5:6), y(2,0:1,-3:-2)",
                             "real, target :: x(-1:0,5:6)\n    real :: y(2,0:1,-3:-2)")
    p.write_text(changed, encoding="ascii")
    f = run(exe, "--check", p)
    assert f.returncode != 0 and f.stderr and not f.stdout, f
