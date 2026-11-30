"""Run the unmodified Numerical Recipes F90 XAMOEBA example."""
import argparse
from pathlib import Path
import subprocess
import tempfile

from nr90_reference import extract


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("archive", type=Path)
    parser.add_argument("--candidate", required=True, type=Path)
    parser.add_argument("--gnu", required=True)
    args = parser.parse_args()
    with tempfile.TemporaryDirectory(prefix="nr90-xamoeba-") as tmp:
        root = Path(tmp)
        extract(args.archive.resolve(), root)
        f90 = root / "f90"
        sources = [f90 / "recipes" / (name + ".f90")
                   for name in ("nrtype", "nrutil", "nr", "amoeba", "bessj0")]
        sources.append(f90 / "examples" / "xamoeba.f90")
        exe = root / "reference.exe"

        def run(*argv):
            result = subprocess.run(argv, cwd=root, capture_output=True, input=b"", timeout=120)
            assert result.returncode == 0 and not result.stderr, result
            return result.stdout

        ffort = args.candidate.resolve()
        run(ffort, "--check", *sources)
        run(args.gnu, "-fcheck=all", "-ffpe-trap=invalid,zero,overflow", *sources, "-o", exe)
        expected = run(exe)
        actual = run(ffort, *sources)
        assert actual.split() == expected.split(), (actual, expected)
        print("PASS: unchanged XAMOEBA outputs match gfortran")


if __name__ == "__main__":
    main()
