"""An exact scoped external function import admits only the checked value path."""
import argparse
from pathlib import Path
import subprocess
import tempfile


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--candidate", type=Path, required=True)
    p.add_argument("--gnu", required=True)
    args = p.parse_args()
    source = Path(__file__).with_name("fixture.f90").read_text()
    with tempfile.TemporaryDirectory() as work:
        root = Path(work)
        src = root / "test.f90"
        exe = root / "gnu.exe"

        def run(*cmd):
            return subprocess.run(cmd, cwd=root, capture_output=True, timeout=45)

        src.write_text(source)
        b = run(args.gnu, "-O0", "-fcheck=all", src, "-o", exe)
        assert b.returncode == 0, b
        ref = run(exe)
        assert ref.returncode == 0 and ref.stdout.split() == [b"17.00"], ref
        cand = run(args.candidate.resolve(), src)
        assert cand.returncode == 0 and cand.stdout == ref.stdout, (cand, ref)
        for mutated in (
            source.replace("    distance = value**2", "    print *, value\n    distance = value**2"),
            source.replace("    use api, only: distance\n", ""),
        ):
            src.write_text(mutated)
            cand = run(args.candidate.resolve(), "--check", src)
            assert cand.returncode == 1 and not cand.stdout, cand


if __name__ == "__main__":
    main()
