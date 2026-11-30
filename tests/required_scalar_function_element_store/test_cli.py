"""An explicit scalar INOUT function can supply one private array element."""
import argparse
from pathlib import Path
import subprocess
import tempfile

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("--candidate", required=True)
parser.add_argument("--gnu", required=True)
args = parser.parse_args()
source = Path(__file__).with_name("witness.f90").read_text(encoding="ascii")

with tempfile.TemporaryDirectory() as wd:
    p = Path(wd, "element.f90")

    def run(*cmd):
        return subprocess.run(cmd, cwd=wd, text=True, capture_output=True, timeout=30)

    p.write_text(source, encoding="ascii")
    built = run(args.gnu, "-std=f2018", "-fcheck=all", p, "-o", "reference")
    assert built.returncode == 0, built
    g, f = run("./reference"), run(args.candidate, p)
    assert g.returncode == f.returncode == 0 and g.stdout == f.stdout, (g, f)
    assert f.stdout.split() == ["2.0", "2.5", "3.0", "3.5", "7"], f

    for wrong in ("x(seed)=next_value(seed)",
                  "x(j)=next_value(seed)+next_value(seed)"):
        p.write_text(source.replace("x(j)=next_value(seed)", wrong), encoding="ascii")
        f = run(args.candidate, "--check", p)
        assert f.returncode != 0 and f.stderr and not f.stdout, (wrong, f)

    p.write_text(source.replace("x(2)=next_value(seed)", "x(3)=next_value(seed)"), encoding="ascii")
    f = run(args.candidate, p)
    assert f.returncode != 0 and "out of bounds" in f.stderr and not f.stdout, f
