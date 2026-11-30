"""Check grouped deallocation/clearing of execution-owned module pointers."""
import argparse
from pathlib import Path
import subprocess
import tempfile

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("--candidate", required=True)
parser.add_argument("--gnu", required=True)
args = parser.parse_args()
source = Path(__file__).with_name("groups.f90").read_text(encoding="ascii")

with tempfile.TemporaryDirectory() as temp:
    path = Path(temp, "groups.f90")

    def run(*argv):
        return subprocess.run(argv, cwd=temp, capture_output=True, text=True, timeout=60)

    path.write_text(source, encoding="ascii")
    built = run(args.gnu, "-std=f2018", "-fcheck=all", path, "-o", "gnu")
    assert built.returncode == 0, built
    gnu, ffort = run("./gnu"), run(args.candidate, path)
    assert gnu.returncode == ffort.returncode == 0, (gnu, ffort)
    assert gnu.stdout == ffort.stdout, (gnu, ffort)
    assert ffort.stdout.split() == "1 1 3 3 3 2 2 4 4 4".split()

    cases = [
        (source.replace("deallocate(owner,work)", "deallocate(owner,view)"), "invalid execution-owned"),
        (source.replace("deallocate(owner,work)", "deallocate(work)\n            deallocate(owner,work)"),
         "grouped deallocate target is not allocated"),
        (source.replace("deallocate(owner,work)", "deallocate(work)"), "cannot nullify allocated"),
        (source.replace("nullify(owner,work,view)", "nullify(owner,work,owner)"), "repeated pointer"),
        (source.replace("deallocate(owner,work)", "deallocate(owner,owner)"), "repeated object"),
    ]
    for text, diagnostic in cases:
        path.write_text(text, encoding="ascii")
        ffort = run(args.candidate, path)
        assert ffort.returncode != 0 and diagnostic in ffort.stderr.lower(), ffort
