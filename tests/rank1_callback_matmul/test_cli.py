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
    source = root / "callback_product.f90"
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
    # Prematurely converting the matrix to default REAL changes 1.00 to 0.00.
    expected = b"   1.00  19.00\n" * 2
    assert run(ref) == expected
    run(candidate, "--check", source)
    assert run(candidate, source) == expected

    # An unproved consumer cannot evaluate or leak the callback result.
    source.write_text(text.replace("result = matmul(matrix, transform(real(points, sp)))",
                                  "result = sum(transform(real(points, sp)))"))
    run(candidate, "--check", source, success=False)
