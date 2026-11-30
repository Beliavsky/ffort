"""An initialized vector in a contained external subroutine persists once."""
import argparse
from pathlib import Path
import subprocess
import tempfile


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--candidate", type=Path, required=True)
    parser.add_argument("--gnu", required=True)
    args = parser.parse_args()
    src = Path(__file__).resolve().with_name("fixture.f90")
    with tempfile.TemporaryDirectory() as directory:
        root = Path(directory)
        exe = root / "reference.exe"

        def run(*command):
            return subprocess.run(command, cwd=root, capture_output=True, timeout=45)

        gnu = run(args.gnu, "-O0", "-fcheck=all", src, "-o", exe)
        assert gnu.returncode == 0, gnu
        gnu = run(exe)
        assert gnu.returncode == 0 and gnu.stdout.split() == [b"8", b"18", b"28"], gnu
        cand = run(args.candidate.resolve(), src)
        assert cand.returncode == 0 and cand.stdout == gnu.stdout, (cand, gnu)


if __name__ == "__main__":
    main()
