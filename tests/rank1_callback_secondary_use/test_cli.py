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
    expected = b"   1.00  19.00   2.00  -2.00\n"
    assert run(ref) == expected
    run(candidate, "--check", source)
    assert run(candidate, source) == expected


    # Attesting a second USE does not authorize an executable helper from it.
    source.write_text(text.replace("    decreasing = ",
                                   "    call not_called\n    decreasing = "))
    run(candidate, "--check", source, success=False)
