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
    assert want == b"   2.50   4.00\n   1.00   2.00\n", want
    run(candidate, "--check", path)
    assert run(candidate, path) == want

    # A callback target cannot gain side effects via this relay.
    path.write_text(source.replace("    power2 = p*p", "    print *, p\n    power2 = p*p"))
    run(candidate, "--check", path, success=False)

    # The writable outer function still owns just one direct assignment.
    path.write_text(source.replace("result = score(power2, 2., err)", "result = 2*score(power2, 2., err)"))
    run(candidate, "--check", path, success=False)

    # Callback arithmetic must not escape the checked private assignment.
    path.write_text(source.replace("    err = func(x+0.5)-func(x-0.5)",
                                   "    print *, func(x+0.5)-func(x-0.5)\n    err = 0."))
    run(candidate, "--check", path, success=False)
