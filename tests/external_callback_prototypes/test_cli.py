"""Check multiple nested callbacks, mutable output, and a scalar extent."""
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

    for old, new in [
        ("dimension(n)", "dimension(minimum)"),
        ("function objective(t)", "function found(t)"),
        ("dimension(:), intent(out) :: dydt", "dimension(:,1), intent(out) :: dydt"),
        ("logical, intent(out)", "logical(8), intent(out)"),
    ]:
        f.write_text(source.replace(old, new, 1))
        a = run(args.candidate.resolve(), "--check", f)
        assert a.returncode, (old, a)
print("PASS multiple external callback signatures, scalar extents, and intrinsic kinds")
