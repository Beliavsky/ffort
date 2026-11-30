import argparse
from pathlib import Path
import subprocess
import tempfile

parser = argparse.ArgumentParser()
parser.add_argument("--candidate", required=True, type=Path)
parser.add_argument("--gnu", required=True)
args = parser.parse_args()
candidate = args.candidate.resolve()
text = Path(__file__).with_name("fixture.f90").read_text()
with tempfile.TemporaryDirectory() as tmp:
    root = Path(tmp)
    source = root / "function_product.f90"
    source.write_text(text)

    def run(*argv, success=True):
        result = subprocess.run(argv, cwd=root, capture_output=True, timeout=45)
        if success:
            assert result.returncode == 0 and not result.stderr, result
        else:
            assert result.returncode != 0 and result.stderr, result
        return result.stdout.replace(b"\r\n", b"\n")

    ref = root / "reference.exe"
    run(args.gnu, "-O0", "-fcheck=all", str(source), "-o", str(ref))
    expected = b"    9.5   3000000009\n   13.0\n"
    assert run(ref) == expected
    run(candidate, "--check", source)
    assert run(candidate, source) == expected


    # A scalar result never makes a writable descriptor dummy safe.
    source.write_text(text.replace("integer(8), intent(in) :: x(:)",
                                   "integer(8), intent(inout) :: x(:)"))
    run(candidate, "--check", source, success=False)
