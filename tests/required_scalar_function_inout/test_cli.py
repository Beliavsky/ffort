import argparse
from pathlib import Path
import subprocess
import tempfile

parser = argparse.ArgumentParser()
parser.add_argument("--candidate", required=True, type=Path)
parser.add_argument("--gnu", required=True)
args = parser.parse_args()
candidate = args.candidate.resolve()
source = Path(__file__).with_name("fixture.f90").read_text()

with tempfile.TemporaryDirectory() as tmp:
    root = Path(tmp)
    path = root / "function_out.f90"
    path.write_text(source)

    def run(*argv, success=True):
        p = subprocess.run(argv, cwd=root, capture_output=True, timeout=60)
        if success:
            assert p.returncode == 0 and not p.stderr, p
        else:
            assert p.returncode != 0 and p.stderr, p
        return p.stdout.replace(b"\r\n", b"\n")

    ref = root / "reference.exe"
    run(args.gnu, "-O0", "-fcheck=all", "-ffpe-trap=invalid,zero,overflow", path, "-o", ref)
    want = run(ref)
    assert want == b"   2   0\n   4   0\n   6   0\n   8   0\n", want
    run(candidate, "--check", path)
    assert run(candidate, path) == want

    for change in ("tick(counter+0) == 1", "tick(counter) == tick(counter)",
                   "(tick(counter) == 1) .and. counter > 0"):
        path.write_text(source.replace("tick(counter) == 1", change))
        run(candidate, "--check", path, success=False)
