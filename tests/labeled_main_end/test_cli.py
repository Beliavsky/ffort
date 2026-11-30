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
    path = root / "end_label.f90"
    path.write_text(source)
    ref = root / "reference.exe"

    def run(*argv, data=b"", success=True):
        r = subprocess.run(argv, cwd=root, input=data, capture_output=True, timeout=45)
        if success:
            assert r.returncode == 0 and not r.stderr, r
        else:
            assert r.returncode != 0 and r.stderr, r
        return r.stdout.replace(b"\r\n", b"\n")

    run(args.gnu, "-O0", "-fcheck=all", path, "-o", ref)
    run(candidate, "--check", path)
    for data, want in [(b"", b""), (b"5\n-2\n", b"   5\n  -2\n")]:
        assert run(candidate, path, data=data) == run(ref, data=data) == want

    # The parser must not loosen unknown or ambiguous label binding.
    path.write_text(source.replace("123 end program", "124 end program"))
    run(candidate, "--check", path, success=False)
    path.write_text(source.replace("123 end program", "123 continue\n123 end program"))
    run(candidate, "--check", path, success=False)
