"""Check rank-two WHERE over privately owned SAVE and closed helper functions."""
import argparse
from pathlib import Path
import subprocess
import tempfile

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("--candidate", required=True)
parser.add_argument("--gnu", required=True)
args = parser.parse_args()
source = Path(__file__).with_name("matrix.f90").read_text(encoding="ascii")

with tempfile.TemporaryDirectory() as temp:
    path = Path(temp, "matrix.f90")

    def run(*argv):
        return subprocess.run(argv, cwd=temp, capture_output=True, text=True, timeout=60)

    path.write_text(source, encoding="ascii")
    built = run(args.gnu, "-std=f2018", "-fcheck=all", "-ffpe-trap=zero,invalid", path, "-o", "gnu")
    assert built.returncode == 0, built
    g = run("./gnu")
    f = run(args.candidate, path)
    assert g.returncode == f.returncode == 0 and g.stdout == f.stdout, (g, f)
    assert f.stdout.split() == ("-99.0 4.0 2.0 -99.0 -99.0 -1.0 714.0 4.0 2.0 814.0 914.0 -1.0").split(), f

    cases = [
        (source.replace("r=add_total(a)", "r=add_total(8.0/den)"), "division by zero"),
        (source.replace("    b=a+sum(a)", "    print *, 'side effect'\n    b=a+sum(a)"), "where requires pure"),
        (source.replace("where (den/=0.0) r=8.0/den", "r=den"), "saved vector writes"),
        (source.replace("where (den/=0.0) r=8.0/den", "where (transpose(den)/=0.0) r=8.0/den"), "target shape"),
    ]
    for text, diagnostic in cases:
        path.write_text(text, encoding="ascii")
        f = run(args.candidate, path)
        assert f.returncode != 0 and diagnostic in f.stderr.lower(), f
