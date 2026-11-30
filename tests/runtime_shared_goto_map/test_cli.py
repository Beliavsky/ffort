"""Verify nested calls use a checked shared GO TO map and retain their own loop state."""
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
        ref = Path(work) / "reference.exe"

        def run(*cmd):
            return subprocess.run(cmd, cwd=work, capture_output=True, timeout=60)

        built = run(args.gnu, "-O0", "-fcheck=all", source, "-o", ref)
        assert built.returncode == 0, built
        gnu = run(ref)
        assert gnu.returncode == 0 and gnu.stdout.split() == [b"12"], gnu
        ff = run(args.candidate.resolve(), source)
        assert ff.returncode == 0 and ff.stdout == gnu.stdout, (ff, gnu)
        capped = run(args.candidate.resolve(), "--max-steps", "16", source)
        assert capped.returncode == 2 and not capped.stdout, capped
        assert b"execution step limit exceeded" in capped.stderr, capped


if __name__ == "__main__":
    main()
