"""Interspersed scale edits keep their value across record movement."""
import argparse
from pathlib import Path
import subprocess
import tempfile

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("--candidate", required=True)
parser.add_argument("--gnu", required=True)
args = parser.parse_args()
source = Path(__file__).with_name("witness.f90").read_text(encoding="ascii")

with tempfile.TemporaryDirectory() as cwd:
    p = Path(cwd, "witness.f90")

    def run(*argv):
        return subprocess.run(argv, cwd=cwd, capture_output=True, text=True, timeout=30)

    p.write_text(source, encoding="ascii")
    built = run(args.gnu, "-std=f2018", "-fcheck=all", p, "-o", "gnu")
    assert built.returncode == 0, built
    g = run("./gnu")
    f = run(args.candidate, p)
    assert g.returncode == f.returncode == 0 and g.stdout == f.stdout, (g, f)
    for edits, output, diagnostic in (
        ("f8.2,129p,e16.6", "1.0,2.0", "between -128 and 127"),
        ("f8.2,8p,e16.6", "1.0,2.0", "invalid for the e precision"),
        ("f8.2,1p,es16.6", "1.0,2.0", "plain e real editing only"),
        ("f8.2,(1p,e16.6)", "1.0,2.0", "outer-level"),
        ("(f8.2),1p,e16.6", "1.0,2.0,3.0", "plain e real editing only"),
    ):
        p.write_text(f"program p\nwrite(*,'({edits})') {output}\nend program\n", encoding="ascii")
        f = run(args.candidate, p)
        assert f.returncode != 0 and not f.stdout and diagnostic in f.stderr.lower(), f
