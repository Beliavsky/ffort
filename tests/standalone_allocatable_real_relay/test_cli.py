"""Compare a bounded INOUT slice and an inherited plain subroutine import."""
import argparse
from pathlib import Path
import subprocess
import tempfile


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--candidate", type=Path, required=True)
    parser.add_argument("--gnu", required=True)
    args = parser.parse_args()
    fixtures = Path(__file__).resolve().parent
    with tempfile.TemporaryDirectory() as work:
        root = Path(work)
        src = root / "witness.f90"
        exe = root / "reference.exe"

        def run(*cmd):
            return subprocess.run(cmd, cwd=root, capture_output=True, timeout=45)

        for name, expected in (
            ("fixture.f90", b"1.00 6.00 9.00 12.00 5.00"),
            ("host.f90", b"19"),
        ):
            source = (fixtures / name).read_text()
            src.write_text(source)
            b = run(args.gnu, "-O0", "-fcheck=all", src, "-o", exe)
            assert b.returncode == 0, b
            ref = run(exe)
            assert ref.returncode == 0 and b" ".join(ref.stdout.split()) == expected, ref
            cand = run(args.candidate.resolve(), src)
            assert cand.returncode == 0 and cand.stdout == ref.stdout, (cand, ref)
        source = (fixtures / "fixture.f90").read_text()
        src.write_text(source.replace("data(2:n+1), 3", "data(2:n+1:2), 3"))
        cand = run(args.candidate.resolve(), src)
        assert cand.returncode == 1 and not cand.stdout, cand


if __name__ == "__main__":
    main()
