"""Differential tests for private storage in a direct lexical parent."""
import argparse
from pathlib import Path
import subprocess
import tempfile

def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--candidate", type=Path, required=True)
    parser.add_argument("--gnu", type=Path, required=True)
    args = parser.parse_args()
    source = Path(__file__).with_name("scratch.f90").read_text()
    with tempfile.TemporaryDirectory() as tmp:
        root = Path(tmp)
        path = root / "case.f90"
        native = root / "reference"
        def run(*cmd):
            return subprocess.run(cmd, cwd=root, capture_output=True, timeout=40)
        loop = source.replace("integer :: n", "integer :: n, j").replace("scratch=x",
                           "do j=1,n\n                scratch=x\n            end do")
        single = source.replace("allocate(scratch(n),signmask(n))",
                                "allocate(scratch(n))\n            allocate(signmask(n))")
        inplace = source.replace("allocate(scratch(n),signmask(n))", "allocate(signmask(n))")
        for name, code in (("grouped", source), ("counted DO", loop),
                           ("single ALLOCATE", single), ("implicit allocation", inplace)):
            path.write_text(code)
            build = run(args.gnu, "-O0", "-fcheck=all", path, "-o", native)
            assert build.returncode == 0, (name, build.stderr)
            ref, check, got = run(native), run(args.candidate, "--check", path), run(args.candidate, path)
            assert ref.returncode == check.returncode == got.returncode == 0, (name, ref, check, got)
            assert ref.stdout == got.stdout == b"   6.000   3.000\n   0.000  15.000   6.000\n", (name, ref, got)
        unsupported = {
            "target": source.replace("real, allocatable", "real, allocatable, target"),
            "saved": source.replace("real, allocatable", "real, allocatable, save"),
            "saved scalar": source.replace("integer :: n", "integer, save :: n"),
            "pure child": source.replace("function part(x)", "pure function part(x)"),
            "nonprivate output": source.replace("scratch=x", "unrelated(1)=0.0\n            scratch=x"),
        }
        for name, code in unsupported.items():
            path.write_text(code)
            rejected = run(args.candidate, "--check", path)
            assert rejected.returncode == 1 and b"Backtrace" not in rejected.stderr, (name, rejected)
        oversized = source.replace("allocate(unrelated(17))", "allocate(unrelated(999995))").replace("unrelated=0.0", "")
        overlapping = source.replace("y=part(x)", "do n=1,2\n            y=part(x)\n        end do")
        for name, code, required in [
            ("parent allocation budget", oversized, b"total array element limit exceeded"),
            ("active parent DO variable", overlapping, b"active host DO variable"),
        ]:
            path.write_text(code)
            check, rejected = run(args.candidate, "--check", path), run(args.candidate, path)
            assert check.returncode == 0 and rejected.returncode == 2 and required in rejected.stderr, (name, check, rejected)
        print("4 GNU differential cases, 5 source rejections, and 2 runtime owner guards")

if __name__ == "__main__":
    main()
