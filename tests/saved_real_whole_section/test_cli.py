"""Check transactional whole-section assignments into owner-local SAVE REAL vectors."""
import argparse
from pathlib import Path
import subprocess
import tempfile

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("--candidate", required=True)
parser.add_argument("--gnu", required=True)
args = parser.parse_args()
source = Path(__file__).with_name("section.f90").read_text(encoding="ascii")

with tempfile.TemporaryDirectory() as temp:
    path = Path(temp, "section.f90")

    def run(*argv):
        return subprocess.run(argv, cwd=temp, capture_output=True, text=True, timeout=60)

    def check(text):
        path.write_text(text, encoding="ascii")
        g = run(args.gnu, "-std=f2018", "-fcheck=all", path, "-o", "gnu")
        assert g.returncode == 0, g
        g = run("./gnu")
        f = run(args.candidate, path)
        assert g.returncode == f.returncode == 0 and g.stdout == f.stdout, (g, f)
        assert f.stdout.split() == "4.0 5.0 6.0 5.0 6.0 7.0 11.0 12.0 13.0 12.0 13.0 14.0".split(), f

    check(source)
    check(source.replace("real(8), save", "real, save").replace("integer :: inputs", "integer(8) :: inputs"))
    cases = [
        (source.replace("accumulated(:)=inputs", "accumulated(:)=inputs(:2)"), "shapes do not conform"),
        (source.replace("inputs=[first, first+1, first+2]", "inputs(:2)=[first, first+1]"), "uninitialized"),
        (source.replace("accumulated(:)=inputs", "accumulated(::-1)=inputs"), "saved vector writes"),
    ]
    for text, diagnostic in cases:
        path.write_text(text, encoding="ascii")
        f = run(args.candidate, path)
        assert f.returncode != 0 and diagnostic in f.stderr.lower() and not f.stdout, f
