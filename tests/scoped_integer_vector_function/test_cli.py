"""Forward a finite private INTEGER vector to a scoped read-only external."""
import argparse
from pathlib import Path
import subprocess
import tempfile

parser = argparse.ArgumentParser()
parser.add_argument("--candidate", required=True, type=lambda p: Path(p).resolve())
parser.add_argument("--gnu", required=True, type=lambda p: Path(p).resolve())
args = parser.parse_args()
source = Path(__file__).with_name("relay.f90").resolve()

with tempfile.TemporaryDirectory() as temp:
    wd = Path(temp)
    native = wd / "native"

    def run(*argv):
        return subprocess.run(argv, cwd=wd, text=True, capture_output=True, timeout=40)

    build = run(args.gnu, "-std=f2008", "-pedantic-errors", "-fcheck=all", source, "-o", native)
    assert build.returncode == 0, build
    gn, ff = run(native), run(args.candidate, source)
    assert gn.returncode == ff.returncode == 0, (gn, ff)
    assert gn.stdout.split() == ff.stdout.split() == [
        "20", "10", "40", "30", "99", "2", "1", "4", "3", "88", "99", "88"
    ], (gn, ff)
    print("PASS: read-only forwarding, two writers, empty prefixes, arbitrary actual lower bounds and untouched tails")

    bad = wd / "bad.f90"
    for old, new in [
        ("valid(n,p)", "valid(n-1,p)"),
        ("valid(n,p)", "valid(n,p(1:n))"),
        ("ok=0", "p(1)=2\n    ok=0"),
        ("call rotate(4,p,a)", "call rotate(4,p,p)"),
        ("    if (valid", "    n=1\n    if (valid"),
    ]:
        bad.write_text(source.read_text().replace(old,new,1))
        ff = run(args.candidate, "--check", bad)
        assert ff.returncode != 0, (new, ff)
    print("PASS: altered extents, sections, writable function dummy, overlapping actuals and bound changes rejected")
