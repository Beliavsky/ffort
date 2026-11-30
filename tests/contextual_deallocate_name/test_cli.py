"""A procedure named DEALLOCATE is distinct from the DEALLOCATE statement."""
import argparse
from pathlib import Path
import subprocess
import tempfile

parser = argparse.ArgumentParser()
parser.add_argument("--candidate", required=True, type=lambda x: Path(x).resolve())
parser.add_argument("--gnu", required=True, type=lambda x: Path(x).resolve())
args = parser.parse_args()
source = Path(__file__).with_name("deallocate_name.f90").resolve()
with tempfile.TemporaryDirectory() as wd:
    exe = Path(wd) / "ref"

    def run(*argv):
        return subprocess.run(argv, cwd=wd, text=True, capture_output=True, timeout=40)

    build = run(args.gnu, "-std=f2008", "-pedantic-errors", "-fcheck=all", source, "-o", exe)
    assert build.returncode == 0, build
    gnu, ff = run(exe), run(args.candidate, source)
    assert gnu.returncode == ff.returncode == 0, (gnu, ff)
    assert gnu.stdout.split() == ff.stdout.split() == ["1"], (gnu, ff)
    print("PASS: elemental DEALLOCATE procedure resets INTENT(OUT); statement still deallocates")

    bad = Path(wd) / "bad.f90"
    bad.write_text(source.read_text().replace("end subroutine deallocate", "end subroutine allocate"))
    ff = run(args.candidate, "--check", bad)
    assert ff.returncode != 0 and "name does not match" in ff.stderr, ff

    bad.write_text(source.read_text().replace("    call deallocate(r)","    call deallocate(r,1)"))
    ff = run(args.candidate, "--check", bad)
    assert ff.returncode != 0, ff
    print("PASS: wrong END name and invalid CALL still rejected")
