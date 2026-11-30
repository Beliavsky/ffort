"""Compare the unchanged XAMEBSA driver on default EOF and wrapped warm input."""
import argparse
from decimal import Decimal
from pathlib import Path
import re
import subprocess
import tempfile

from nr90_reference import extract


def normalize(text):
    # List-directed input echo can differ in spacing and exponent spelling;
    # preserve the numeric value, then compare all other printed tokens.
    return re.sub(rb"T=\s*(\S+)\s+IITER=\s*([0-9]+)",
                  lambda m: b"T= " + str(Decimal(m[1].decode()).normalize()).encode() + b" IITER= " + m[2],
                  text).split()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("archive", type=Path)
    parser.add_argument("--candidate", required=True, type=Path)
    parser.add_argument("--gnu", required=True)
    args = parser.parse_args()
    with tempfile.TemporaryDirectory(prefix="nr90-xamebsa-") as tmp:
        root = Path(tmp)
        extract(args.archive.resolve(), root)
        f90 = root / "f90"
        files = [f90 / "recipes" / (name + ".f90")
                 for name in ("nrtype", "nrutil", "nr", "amebsa", "ran_state", "ran1")]
        files.append(f90 / "examples" / "xamebsa.f90")
        exe = root / "reference.exe"

        def run(*argv, data=b""):
            r = subprocess.run(argv, cwd=root, capture_output=True, input=data, timeout=180)
            assert r.returncode == 0 and not r.stderr, r
            return r.stdout

        run(args.gnu, "-O0", "-fwrapv", "-fcheck=all", "-ffpe-trap=invalid,zero,overflow", *files, "-o", exe)
        ffort = args.candidate.resolve()
        run(ffort, "--check", *files)
        eof = run(ffort, *files)
        assert eof.split() == run(exe).split() and b"NORMAL COMPLETION" in eof
        data = b"0.01 200\n"
        expected = run(exe, data=data)
        actual = run(ffort, "--wrap-int32", *files, data=data)
        assert b"NORMAL COMPLETION" in actual and b"0.1010010E+06" in actual
        assert normalize(actual) == normalize(expected), (actual, expected)
        print("PASS: unchanged XAMEBSA default EOF and non-EOF wrapped calculations match gfortran")


if __name__ == "__main__":
    main()
