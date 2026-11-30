"""Check direct scoped numeric input/OUT/OUT vector passing."""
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
        native = root / "reference"
        def run(*cmd):
            return subprocess.run(cmd, cwd=root, capture_output=True, timeout=40)
        double = source.replace("real,", "real(8),").replace("real ::", "real(8) ::").replace("2, 0.5,", "2, 0.5_8,")
        kw = source.replace("interpolate(2, 0.5, x, y, work)", "interpolate(a=0.5, work=work, n=2, y=y, x=x)")
        for name, code in (("real4", source), ("real8", double), ("keyword", kw)):
            path.write_text(code)
            build = run(args.gnu, "-O0", "-fcheck=all", path, "-o", native)
            assert build.returncode == 0, (name, build.stderr)
            ref, check, got = run(native), run(args.candidate, "--check", path), run(args.candidate, path)
            assert ref.returncode == check.returncode == got.returncode == 0, (name, ref, check, got)
            assert ref.stdout == got.stdout == b"   1.500   2.500  -2.500\n   3.000   5.000  -5.000\n", (name, ref, got)
        unsupported = {
            "same outputs": source.replace("0.5, x, y, work", "0.5, x, y, y"),
            "input overwritten": source.replace("0.5, x, y, work", "0.5, x, x, work"),
            "expression output": source.replace("0.5, x, y, work", "0.5, x, y*2.0, work"),
            "output section": source.replace("0.5, x, y, work", "0.5, x, y, work(:)"),
        }
        for name, code in unsupported.items():
            path.write_text(code)
            rejected = run(args.candidate, "--check", path)
            assert rejected.returncode == 1 and b"Backtrace" not in rejected.stderr, (name, rejected)
        print("3 GNU comparisons and 4 rejected writable-vector associations")

if __name__ == "__main__":
    main()
