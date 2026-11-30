"""Compare allocated pointer results and a repeated input/return with GNU."""
import argparse
from pathlib import Path
import subprocess
import tempfile


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--candidate", type=Path, required=True)
    parser.add_argument("--gnu", required=True)
    args = parser.parse_args()
    source = Path(__file__).with_name("fixture.f90").read_text()
    with tempfile.TemporaryDirectory() as directory:
        root = Path(directory)
        src = root / "witness.f90"
        exe = root / "reference.exe"

        def run(*command):
            return subprocess.run(command, cwd=root, capture_output=True, timeout=45)

        src.write_text(source)
        ref = run(args.gnu, "-std=f2018", "-O0", "-fcheck=all", src, "-o", exe)
        assert ref.returncode == 0, ref
        ref = run(exe)
        assert ref.returncode == 0, ref
        assert [row.split() for row in ref.stdout.splitlines()] == [
            [b"1.00", b"2.00", b"-1.00", b"-2.00"],
            [b"3.00", b"4.00", b"5.00", b"-3.00", b"-4.00", b"-5.00"],
        ], ref
        cand = run(args.candidate.resolve(), src)
        assert cand.returncode == 0 and cand.stdout == ref.stdout, (cand, ref)
        src.write_text(source.replace("axes(2,a,b)", "axes(2,a,a)"))
        cand = run(args.candidate.resolve(), src)
        assert cand.returncode == 1 and not cand.stdout and b"distinct" in cand.stderr, cand
        borrowed = source.replace("    call axes(2,a,b)", "    real, target :: foreign(2)\n    a => foreign\n    call axes(2,a,b)")
        src.write_text(borrowed)
        cand = run(args.candidate.resolve(), src)
        assert cand.returncode != 0 and not cand.stdout, cand
        src.write_text(source.replace("axes(2,a,b)", "axes(60000,a,b)"))
        cand = run(args.candidate.resolve(), src)
        assert cand.returncode != 0 and not cand.stdout, cand


if __name__ == "__main__":
    main()
