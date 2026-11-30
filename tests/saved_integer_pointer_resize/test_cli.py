"""Check exact saved INTEGER owner replacement and invalidation of old views."""
import argparse
from pathlib import Path
import subprocess
import tempfile

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("--candidate", required=True)
parser.add_argument("--gnu", required=True)
args = parser.parse_args()
source = Path(__file__).with_name("owner-resize.f90").read_text(encoding="ascii")

with tempfile.TemporaryDirectory() as temp:
    path = Path(temp, "owner-resize.f90")

    def run(*argv):
        return subprocess.run(argv, cwd=temp, capture_output=True, text=True, timeout=60)

    zero_size = (source.replace("vec=>enlarge(vec,2)", "vec=>enlarge(vec,0)")
                 .replace("vec(2)=8", "if(size(vec)/=0)error stop 4")
                 .replace("print '(6i4)',owner(:,2),vec", "print '(4i4)',owner(:,2)"))
    for text, expected in [
        (source, ["3", "5", "6", "6", "7", "8"]),
        (source.replace("owner=>enlarge", "owner=>grow"), ["3", "5", "6", "6", "7", "8"]),
        (zero_size, ["3", "5", "6", "6"]),
    ]:
        path.write_text(text, encoding="ascii")
        native = run(args.gnu, "-std=f2018", "-fcheck=all", path, "-o", "gnu")
        assert native.returncode == 0, native
        gnu, ffort = run("./gnu"), run(args.candidate, path)
        assert gnu.returncode == ffort.returncode == 0, (gnu, ffort)
        assert gnu.stdout == ffort.stdout, (gnu, ffort)
        assert ffort.stdout.split() == expected

    failures = [
        (source.replace("col=>owner(2:,2)", ""), "column view is not live"),
        (source.replace("vec=>enlarge(vec,2)", "col=>enlarge(col,2)"), "invalid execution-owned module integer pointer storage"),
        (source.replace("vec=>enlarge(vec,2)", "vec=>enlarge(col,2)"), "owner resize"),
        (source.replace("owner=>enlarge(owner,4,2)", "owner=>enlarge(owner,500000,2)"), "array element limit"),
    ]
    for text, diagnostic in failures:
        path.write_text(text, encoding="ascii")
        ffort = run(args.candidate, path)
        assert ffort.returncode != 0 and diagnostic in ffort.stderr.lower(), ffort
