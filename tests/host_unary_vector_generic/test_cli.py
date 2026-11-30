"""Check inherited generic bindings in an ordinary internal array function."""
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
        keyword = source.replace("out=rescale(scratch)", "out=rescale(x=scratch)")
        local = source.replace("out=rescale(scratch)", "out=rescale(input)")
        vector_only = source[:source.index("        function scale_scalar")] + source[source.index("        function scale_vector"):]
        implementation = """function scale_vector(x)
    implicit none
    real, intent(in) :: x(:)
    real :: scale_vector(size(x))
    scale_vector=3.0*x"""
        renamed = """function scale_vector(values)
    implicit none
    real, intent(in) :: values(:)
    real :: scale_vector(size(values))
    scale_vector=3.0*values"""
        different_names = keyword.replace(implementation, renamed)
        assert different_names != keyword
        for name, code in (("paired generic", source), ("keyword", keyword),
                           ("prototype keyword differs from definition", different_names),
                           ("local dummy", local), ("single vector specific", vector_only)):
            path.write_text(code)
            build = run(args.gnu, "-O0", "-fcheck=all", path, "-o", native)
            assert build.returncode == 0, (name, build.stderr)
            ref, check, got = run(native), run(args.candidate, "--check", path), run(args.candidate, path)
            assert ref.returncode == check.returncode == got.returncode == 0, (name, ref, check, got)
            assert ref.stdout == got.stdout == b"  -3.000   6.000\n   0.000  12.000  -9.000\n", (name, ref, got)
        unsupported = {
            "not imported": source.replace("    use operators, only: rescale\n", ""),
            "section actual": source.replace("out=rescale(scratch)", "out=rescale(scratch(:))"),
            "scalar overload": source.replace("out=rescale(scratch)", "out=rescale(scratch(1))"),
            "wrong keyword": source.replace("out=rescale(scratch)", "out=rescale(z=scratch)"),
            "keyword from implementation only": different_names.replace("x=scratch", "values=scratch"),
            "generic shape mismatch": source.replace("scale_vector(size(x))", "scale_vector(1)"),
        }
        for name, code in unsupported.items():
            path.write_text(code)
            rejected = run(args.candidate, "--check", path)
            assert rejected.returncode == 1 and b"Backtrace" not in rejected.stderr, (name, rejected)
        print("5 GNU comparisons and 6 rejected unsupported inherited generic calls")

if __name__ == "__main__":
    main()
