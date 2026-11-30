"""Exercise one isolated stateful function evaluation per loop iteration."""
import argparse
from pathlib import Path
import subprocess
import tempfile


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--gnu", required=True)
    p.add_argument("--candidate", type=Path, required=True)
    args = p.parse_args()
    source = Path(__file__).with_name("fixture.f90").read_text()
    with tempfile.TemporaryDirectory() as directory:
        root = Path(directory)
        src = root / "witness.f90"
        exe = root / "reference.exe"
        src.write_text(source)

        def run(*command):
            return subprocess.run(command, cwd=root, capture_output=True, timeout=45)

        ref = run(args.gnu, "-O0", "-fcheck=all", src, "-o", exe)
        assert ref.returncode == 0, ref
        ref = run(exe)
        assert ref.returncode == 0, ref
        expected = ["12 1", "13 2", "14 3", "14.0 4"]
        assert [" ".join(line.split()) for line in ref.stdout.decode().splitlines()] == expected, ref
        cand = run(args.candidate.resolve(), src)
        assert cand.returncode == 0 and cand.stdout == ref.stdout, (cand, ref)
        for expr, extra in (
            ("int(next_value(x)) + total", ""),
            ("int(next_value(x)) + int(next_value(x))", ""),
            ("int(next_value(x)) + 1", "pure "),
        ):
            modified = source.replace("int(next_value(x)) + 1", expr)
            if extra:
                modified = modified.replace("real function next_value(x)", extra + "real function next_value(x)")
            src.write_text(modified)
            cand = run(args.candidate.resolve(), src)
            assert cand.returncode != 0 and not cand.stdout, cand
            assert (b"isolated MAIN assignment" in cand.stderr if not extra else (b"pure" in cand.stderr.lower() or b"Only modules followed by one PROGRAM" in cand.stderr)), cand


if __name__ == "__main__":
    main()
