"""Check fixed shapes and a named external generic without binding its bodies."""
import argparse
from pathlib import Path
import subprocess
import tempfile

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("--candidate", type=Path, required=True)
parser.add_argument("--gnu", type=Path, required=True)
args = parser.parse_args()
source = Path(__file__).with_name("case.f90").read_text()
with tempfile.TemporaryDirectory() as temp:
    f = Path(temp) / "case.f90"
    ref = Path(temp) / "reference.exe"

    def run(*argv):
        return subprocess.run(argv, cwd=temp, capture_output=True, timeout=35)

    f.write_text(source)
    build = run(args.gnu.resolve(), "-std=f2018", "-fcheck=all", f, "-o", ref)
    assert not build.returncode, build
    g, a = run(ref), run(args.candidate.resolve(), f)
    assert not g.returncode and not a.returncode and g.stdout == a.stdout, (g, a)

    for old, new, diagnostic in [
        ("print '(i4)', 31", "print *, curve(1.0)", "external generic interface"),
        ("print '(i4)', 31", "print *, vector_curve([1.0])", "no supported bundled"),
        ("dimension(size(x))", "dimension(size(x,2))", None),
        ("dimension(4,4)", "dimension(:,4)", None),
        ("end interface curve", "end interface wrong", None),
    ]:
        f.write_text(source.replace(old, new, 1))
        a = run(args.candidate.resolve(), "--check", f)
        assert a.returncode, (old, a)
        if diagnostic:
            assert diagnostic in a.stderr.decode().lower(), a
print("PASS named external prototypes, literal/symbolic shapes and non-callability")
