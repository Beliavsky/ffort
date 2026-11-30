"""An omitted ACTION for OLD is a read-only, preauthorized virtual OPEN."""
import argparse
import subprocess
import tempfile
from pathlib import Path

parser = argparse.ArgumentParser()
parser.add_argument("--candidate", required=True)
parser.add_argument("--gnu", required=True)
args = parser.parse_args()
source = Path(__file__).with_name("input.f90").read_text(encoding="utf-8")
with tempfile.TemporaryDirectory() as temp:
    path = Path(temp, "input.f90")
    payload = Path(temp, "payload.dat")
    payload.write_bytes(b"77\n")

    def run(*argv):
        return subprocess.run(argv, cwd=temp, capture_output=True, text=True, timeout=60)

    path.write_text(source, encoding="utf-8")
    gnu = run(args.gnu, "-std=f2018", "-fcheck=all", path, "-o", "gnu")
    assert gnu.returncode == 0, gnu
    gnu = run("./gnu")
    candidate = run(args.candidate, "--resource", "payload.dat=payload.dat", path)
    assert gnu.returncode == candidate.returncode == 0, (gnu, candidate)
    assert gnu.stdout == candidate.stdout == "77\n"
    candidate = run(args.candidate, path)
    assert candidate.returncode != 0 and candidate.stdout == "", candidate

    path.write_text(source.replace("if (ios /= 0) stop 1", "print '(i0)', ios\n    stop"), encoding="utf-8")
    candidate = run(args.candidate, "--output-resource", "payload.dat", path)
    assert candidate.returncode == 0 and candidate.stdout == "510\n", candidate

    path.write_text(source.replace("read(input_unit, *) x", "write(input_unit, '(a)', iostat=ios) 'changed'\n    x = ios"),
                    encoding="utf-8")
    candidate = run(args.candidate, "--resource", "payload.dat=payload.dat", path)
    assert candidate.returncode == 0 and candidate.stdout.strip() not in ("", "0"), candidate
    assert payload.read_bytes() == b"77\n"

    for selector in ("status='unknown',", "", "status='old', position='rewind',"):
        path.write_text(source.replace("status='OLD',", selector), encoding="utf-8")
        candidate = run(args.candidate, "--check", path)
        assert candidate.returncode != 0 and "Invalid virtual OPEN/CLOSE" in candidate.stderr, candidate
