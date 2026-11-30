"""Check explicit MAIN same-sized REAL function interface and reject shape mismatches."""
import argparse
from pathlib import Path
import subprocess
import tempfile


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--candidate", type=Path, required=True)
    parser.add_argument("--gnu", required=True)
    args = parser.parse_args()
    source = Path(__file__).with_name("fixture.f90")
    with tempfile.TemporaryDirectory() as directory:
        root = Path(directory)
        fixture = root / "witness.f90"
        exe = root / "reference.exe"

        def run(*cmd):
            return subprocess.run(cmd, cwd=root, capture_output=True, timeout=60)

        original = source.read_text()
        fixture.write_text(original)
        built = run(args.gnu, "-std=f2018", "-O0", "-fcheck=all", fixture, "-o", exe)
        assert built.returncode == 0, built
        ref = run(exe)
        assert ref.returncode == 0 and ref.stdout == b"42\n", ref
        ffort = args.candidate.resolve()
        checked = run(ffort, "--check", fixture)
        assert checked.returncode == 0, checked
        cand = run(ffort, fixture)
        assert cand.returncode == 0 and cand.stdout == ref.stdout, cand
        for before, after in (
            ("dimension(size(x)) :: plus_sum", "dimension(3) :: plus_sum"),
            ("sp = kind(1.0)", "sp = 8"),
            ("dimension(size(x)) :: plus_sum", "dimension(size(not_x)) :: plus_sum"),
        ):
            fixture.write_text(original.replace(before, after, 1))
            bad = run(ffort, "--check", fixture)
            assert bad.returncode == 1 and not bad.stdout, bad


if __name__ == "__main__":
    main()
