"""Compare all eleven rows from the unchanged, RNG-driven Numerical Recipes XKSTWO."""
import argparse
from decimal import Decimal
from pathlib import Path
import subprocess
import tempfile

from nr90_reference import extract


def observations(output):
    lines = [line for line in output.decode("ascii").splitlines() if line.strip()]
    assert lines[0].split() == "Variance Ratio K-S Statistic Probability".split(), lines
    rows = tuple(tuple(map(Decimal, line.split())) for line in lines[1:])
    assert len(rows) == 11 and all(len(row) == 3 for row in rows), rows
    assert tuple(row[0] for row in rows) == tuple(Decimal(10+i)/10 for i in range(11)), rows
    return rows


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("archive", type=Path)
    parser.add_argument("--gnu", required=True)
    parser.add_argument("--candidate", required=True, type=Path)
    parser.add_argument("--timeout", type=int, default=1900)
    args = parser.parse_args()
    if args.timeout < 1:
        parser.error("--timeout must be positive")
    with tempfile.TemporaryDirectory(prefix="nr90-kstwo-driver-") as work:
        root = Path(work)
        extract(args.archive.resolve(), root)
        source = root / "f90/recipes"
        bundle = [source / (name + ".f90") for name in
                  ("nrtype", "nrutil", "nr", "probks", "gasdev", "indexx",
                   "kstwo", "ran_state", "sort2", "ran1")]
        bundle.append(root / "f90/examples/xkstwo.f90")
        exe = root / "reference.exe"

        def run(*cmd):
            return subprocess.run(cmd, cwd=root, capture_output=True, timeout=args.timeout)

        built = run(args.gnu, "-O0", "-fwrapv", "-fcheck=all", *bundle, "-o", exe)
        assert built.returncode == 0, built
        reference = run(exe)
        assert reference.returncode == 0, reference
        ff = args.candidate.resolve()
        checked = run(ff, "--check", *bundle)
        assert checked.returncode == 0, checked
        candidate = run(ff, "--wrap-int32", "--max-steps", "100000000", *bundle)
        assert candidate.returncode == 0, candidate
        assert observations(candidate.stdout) == observations(reference.stdout), (candidate, reference)
        print("PASS unchanged XKSTWO in opt-in wrapping mode: all 11 rows match gfortran",
              "(also byte identical)" if candidate.stdout == reference.stdout else "(numeric values)")


if __name__ == "__main__":
    main()
