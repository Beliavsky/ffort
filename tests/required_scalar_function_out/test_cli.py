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
    assert want == b"   4.00   0\n   0.00   1\n", want
    run(candidate, "--check", path)
    assert run(candidate, path) == want

    # An OUT call can now be the only effect in a required arithmetic result.
    path.write_text(source.replace("safe_quotient(8., 2., flag)", "safe_quotient(8., 2., flag)+1."))
    run(args.gnu, "-O0", "-fcheck=all", path, "-o", ref)
    assert run(candidate, path) == run(ref) == b"   5.00   0\n   0.00   1\n"

    # No writable expressions or duplicate/overlapping direct bindings.
    for replacement in ("safe_quotient(8., 2., flag+0)", "safe_quotient(8., 2., 9)",
                        "safe_quotient(8., 2., flag)+real(flag)"):
        path.write_text(source.replace("safe_quotient(8., 2., flag)", replacement))
        run(candidate, "--check", path, success=False)

    # With identical types, neither an input cell nor the result cell may
    # be the required writable actual.
    same_type = source.replace("integer, intent(out) :: status", "real, intent(out) :: status").replace(
        "integer :: flag", "real :: flag").replace("(f7.2,i4)", "(2f7.2)")
    for change in ("result = safe_quotient(flag, 2., flag)", "flag = safe_quotient(8., 2., flag)"):
        path.write_text(same_type.replace("result = safe_quotient(8., 2., flag)", change))
        run(candidate, "--check", path, success=False)

    path.write_text(source.replace("integer, intent(out)", "integer, intent(inout)", 1))
    run(candidate, "--check", path, success=False)

    # An OUT dummy starts undefined even when its caller actual had a value.
    undefined = source.replace("status = 1", "if (a < 0.) status = 1")
    path.write_text(undefined)
    run(candidate, "--check", path)
    failure = subprocess.run([candidate, path], cwd=root, capture_output=True, timeout=60)
    assert failure.returncode != 0 and b"read of uninitialized variable flag" in failure.stderr, failure
