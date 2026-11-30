"""Test a saved INTEGER vector cell as a read-only scalar in a derivative relay."""
import argparse
from pathlib import Path
import subprocess
import tempfile

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("--candidate", required=True)
parser.add_argument("--gnu", required=True)
args = parser.parse_args()
source = Path(__file__).with_name("relay.f90").read_text(encoding="ascii")

with tempfile.TemporaryDirectory() as temp:
    path = Path(temp, "relay.f90")

    def run(*argv):
        return subprocess.run(argv, cwd=temp, capture_output=True, text=True, timeout=60)

    path.write_text(source, encoding="ascii")
    built = run(args.gnu, "-std=f2018", "-fcheck=all", path, "-o", "gnu")
    assert built.returncode == 0, built
    g = run("./gnu")
    f = run(args.candidate, path)
    assert g.returncode == f.returncode == 0 and g.stdout == f.stdout, (g, f)
    assert f.stdout.split() == ["12.00", "24.00"], f

    cases = [
        (source.replace("z,2,double_data", "z,4,double_data"), "out of bounds"),
        (source.replace("weights(3)=[2,3,7]", "weights(3)"), "uninitialized"),
    ]
    for text, diagnostic in cases:
        path.write_text(text, encoding="ascii")
        f = run(args.candidate, path)
        assert f.returncode != 0 and diagnostic in f.stderr.lower() and not f.stdout, f
