import argparse
from pathlib import Path
import subprocess
import tempfile

parser = argparse.ArgumentParser()
parser.add_argument("--candidate", required=True, type=Path)
parser.add_argument("--gnu", required=True)
args = parser.parse_args()
candidate = args.candidate.resolve()
source = Path(__file__).with_name("count.f90").read_text()
with tempfile.TemporaryDirectory() as tmp:
    root = Path(tmp)
    f90 = root / "count.f90"
    f90.write_text(source)

    def run(*argv, success=True):
        r = subprocess.run(argv, cwd=root, capture_output=True, timeout=45)
        if success:
            assert r.returncode == 0 and not r.stderr, r
        else:
            assert r.returncode != 0 and r.stderr, r
        return r.stdout.replace(b"\r\n", b"\n")

    ref = root / "reference.exe"
    run(args.gnu, "-O0", "-fcheck=all", str(f90), "-o", str(ref))
    expected = b"   4.0   4.0   4.0   2.0   2.0   5   6\n"
    assert run(ref) == expected
    run(candidate, "--check", f90)
    assert run(candidate, f90) == expected
    # The interface and definition must name the same positional extent.
    # Declared result extent N is not interchangeable with SIZE(input), or
    # with a different scalar expression, even for an agreeing call.
    for bad in ("size(input)", "n+0"):
        assert "integer :: shifted(n)" in source
        f90.write_text(source.replace("integer :: shifted(n)", f"integer :: shifted({bad})", 1))
        run(candidate, "--check", f90, success=False)
