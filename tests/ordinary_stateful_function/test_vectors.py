"""Require owned, contiguous vector output in an isolated scalar function."""
import argparse
from pathlib import Path
import subprocess
import tempfile


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--gnu", required=True)
    parser.add_argument("--candidate", type=Path, required=True)
    args = parser.parse_args()
    source = Path(__file__).with_name("vector.f90").read_text()
    with tempfile.TemporaryDirectory() as work:
        root = Path(work)
        src = root / "test.f90"
        exe = root / "reference.exe"

        def run(*command):
            return subprocess.run(command, cwd=root, capture_output=True, timeout=45)

        src.write_text(source)
        built = run(args.gnu, "-O0", "-fcheck=all", src, "-o", exe)
        assert built.returncode == 0, built
        ref = run(exe)
        assert ref.returncode == 0, ref
        assert [" ".join(line.split()) for line in ref.stdout.decode().splitlines()] == ["13.0 5", "27.0 9"]
        result = run(args.candidate.resolve(), src)
        assert result.returncode == 0 and result.stdout == ref.stdout, (result, ref)
        for original, bad in (
            ("fill(x(2:n+1))", "fill(x(2:n+1:2))"),
            ("real :: x(5), y(2)", "real, target :: x(5), y(2)"),
        ):
            src.write_text(source.replace(original, bad))
            result = run(args.candidate.resolve(), src)
            assert result.returncode != 0 and not result.stdout, result


if __name__ == "__main__":
    main()
