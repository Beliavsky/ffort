"""Differential tests for elemental SCALE broadcasting and shape checks."""
import argparse
from pathlib import Path
import subprocess
import tempfile

def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--candidate", type=Path, required=True)
    parser.add_argument("--gnu", type=Path, required=True)
    args = parser.parse_args()
    source = Path(__file__).with_name("case.f90").read_text()
    with tempfile.TemporaryDirectory() as tmp:
        root = Path(tmp)
        path = root / "case.f90"
        exe = root / "reference"
        def run(*cmd):
            return subprocess.run(cmd, cwd=root, capture_output=True, timeout=40)
        path.write_text(source)
        build = run(args.gnu, "-O0", "-fcheck=all", path, "-o", exe)
        assert build.returncode == 0, build
        ref, check, got = run(exe), run(args.candidate, "--check", path), run(args.candidate, path)
        assert ref.returncode == check.returncode == got.returncode == 0, (ref, check, got)
        assert ref.stdout == got.stdout, (ref, got)
        for code in (source.replace("y=scale(x,i)", "y=scale(x,x)"),
                     source.replace("y=scale(x,i)", "y=scale(i,i)"),
                     source.replace("cube=scale(2.0_8,shifts)", "cube=scale(matrix,shifts)")):
            path.write_text(code)
            r = run(args.candidate, "--check", path)
            assert r.returncode == 1 and b"Backtrace" not in r.stderr, r
        path.write_text(source.replace("y=scale(x,i)", "y=scale(x,i(:2))"))
        check, r = run(args.candidate, "--check", path), run(args.candidate, path)
        assert check.returncode == 0 and r.returncode == 2 and b"shapes do not conform" in r.stderr, (check, r)
        path.write_text(source.replace("i=[1,2,-1]", "i=[1,2000,-1]"))
        r = run(args.candidate, path)
        assert r.returncode == 2 and b"SCALE result overflows supported REAL kind" in r.stderr, r
        print("6 GNU output rows, 4 type/shape rejections and 1 overflow guard")

if __name__ == "__main__":
    main()
