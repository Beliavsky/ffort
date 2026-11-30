"""Check initialized rank-two SAVE storage and ownership through the CLI."""
import argparse
from pathlib import Path
import subprocess
import tempfile

parser = argparse.ArgumentParser()
parser.add_argument("--candidate", required=True, type=lambda x: Path(x).resolve())
parser.add_argument("--gnu", required=True, type=lambda x: Path(x).resolve())
args = parser.parse_args()
fixtures = Path(__file__).resolve().parent

with tempfile.TemporaryDirectory() as root:
    wd = Path(root)
    exe = wd / "ref"

    def run(*argv):
        return subprocess.run(argv, cwd=wd, text=True, capture_output=True, timeout=30)

    for filename, expected in [
        ("real_reshape.f90", "2 4 3 4"),
        ("scope_isolation.f90", "3 3 4 13"),
    ]:
        source = fixtures / filename
        built = run(args.gnu, "-std=f2008", "-pedantic-errors", "-fcheck=all", source, "-o", exe)
        assert built.returncode == 0, built
        gnu, ffort = run(exe), run(args.candidate, source)
        assert gnu.returncode == ffort.returncode == 0, (gnu, ffort)
        assert gnu.stdout.split() == ffort.stdout.split() == expected.split(), (gnu, ffort)
        print("PASS:", filename)

    text = (fixtures / "real_reshape.f90").read_text()
    for label, source in [
        ("shape mismatch", text.replace("[2,2])", "[1,4])")),
        ("nonconstant", text.replace("    real(8) :: a", "    integer :: n\n    real(8) :: a").replace("[2,2])", "[2,n])")),
        ("whole-matrix store not supported", text.replace("a(1,1)=a(1,1)+1d0", "a=0d0")),
        ("writable alias escape not supported", text.replace("a(1,1)=a(1,1)+1d0", "call escape(a)").replace("    print *,int(a(1,1)),int(a(2,2))", "") + """
subroutine escape(a)
    real(8), intent(inout) :: a(2,2)
    a(1,1)=0d0
end subroutine
"""),
    ]:
        changed = wd / "change.f90"
        changed.write_text(source)
        rejected = run(args.candidate, changed)
        assert rejected.returncode != 0 and not rejected.stdout, (label, rejected)
        print("PASS:", label)
