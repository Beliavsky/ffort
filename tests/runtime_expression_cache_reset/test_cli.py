"""Verify repeated cache invalidation for changing materialized payloads and lengths."""
import argparse
from pathlib import Path
import subprocess
import tempfile


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--candidate", type=Path, required=True)
    parser.add_argument("--gnu", required=True)
    args = parser.parse_args()
    source = Path(__file__).with_name("fixture.f90").resolve()
    with tempfile.TemporaryDirectory() as work:
        reference = Path(work) / "reference.exe"

        def run(*cmd):
            return subprocess.run(cmd, cwd=work, capture_output=True, timeout=60)

        GNU = run(args.gnu, "-O0", "-fcheck=all", source, "-o", reference)
        assert GNU.returncode == 0, GNU
        ref = run(reference)
        ff = run(args.candidate.resolve(), source)
        expected = [b"1 t", b"2 3 4", b"2 tt", b"3 3", b"3 ttt", b"", b"4 tttt", b"", b"done"]
        normalize = lambda output: [b" ".join(line.split()) for line in output.splitlines()]
        assert ref.returncode == ff.returncode == 0, (ref, ff)
        assert normalize(ref.stdout) == normalize(ff.stdout) == expected, (ref, ff)


if __name__ == "__main__":
    main()
