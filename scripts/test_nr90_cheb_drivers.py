"""Compare the six unchanged CHEBFT-driven examples with gfortran."""
import argparse
from pathlib import Path
import re
import subprocess
import tempfile

from nr90_reference import extract


RECIPES = {
    "xchebft": ("chebft",),
    "xchebpc": ("chebpc", "chebft"),
    "xpcshft": ("chebpc", "chebft", "pcshft"),
    "xchebev": ("chebev", "chebft"),
    "xchder": ("chder", "chebev", "chebft"),
    "xchint": ("chebev", "chebft", "chint"),
}
NUMERIC_ROW = re.compile(rb"(\s+-?\d+\.\d+){3,4}\s*")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("archive", type=Path)
    parser.add_argument("--candidate", required=True, type=Path)
    parser.add_argument("--gnu", required=True)
    args = parser.parse_args()

    with tempfile.TemporaryDirectory(prefix="nr90-cheb-drivers-") as tmp:
        root = Path(tmp)
        extract(args.archive.resolve(), root)
        f90 = root / "f90"
        ffort = args.candidate.resolve()
        reference = root / "reference.exe"

        def run(*argv, data=b""):
            result = subprocess.run(argv, cwd=root, capture_output=True, input=data, timeout=120)
            assert result.returncode == 0 and not result.stderr, result
            # Only platform newline conventions are normalized.
            return result.stdout.replace(b"\r\n", b"\n")

        for name, dependencies in RECIPES.items():
            files = [f90 / "recipes" / (stem + ".f90")
                     for stem in ("nrtype", "nrutil", "nr", *dependencies)]
            files.append(f90 / "examples" / (name + ".f90"))
            run(args.gnu, "-O0", "-fcheck=all", "-ffpe-trap=invalid,zero,overflow",
                *files, "-o", reference)
            run(ffort, "--check", *files)
            for n in (6, 12):
                data = f"{n}\n0\n".encode()
                want = run(reference, data=data)
                assert sum(bool(NUMERIC_ROW.fullmatch(line)) for line in want.splitlines()) == 16, want
                got = run(ffort, *files, data=data)
                assert got == want, (name, n, got, want)
            print(f"PASS: unchanged {name.upper()} agrees with gfortran for both 6 and 12 terms")


if __name__ == "__main__":
    main()
