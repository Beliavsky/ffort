"""Compare every printed value from unchanged Numerical Recipes XPERIOD."""
import argparse
from decimal import Decimal
from pathlib import Path
import subprocess
import tempfile

from nr90_reference import extract


def observations(output, method="PERIOD", peak=38):
    lines = output.decode("ascii").splitlines()
    assert len(lines) == 13, lines
    assert lines[0].strip() == f"{method} results for test signal (cos(0.6x) + noise):"
    header = lines[1].split()
    assert header[:3] == ["NOUT,JMAX,PROB=", "180", str(peak)], header
    table = [line.split() for line in lines[2:]]
    assert all(len(row) == 3 for row in table), table
    assert [int(row[0]) for row in table] == list(range(peak-5, peak+6)), table
    # Decimal comparison normalizes list-directed whitespace/exponent formatting
    # without accepting any difference in the actual printed numeric values.
    return Decimal(header[3]), [tuple(Decimal(word) for word in row) for row in table]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("archive", type=Path)
    parser.add_argument("--gnu", required=True)
    parser.add_argument("--candidate", type=Path, required=True)
    args = parser.parse_args()
    with tempfile.TemporaryDirectory(prefix="nr90-period-") as temp:
        root = Path(temp)
        extract(args.archive.resolve(), root)
        names = ("nrtype", "nrutil", "nr", "avevar", "gasdev", "period", "ran_state", "ran1")
        sources = [root / "f90/recipes" / (name + ".f90") for name in names]
        sources.append(root / "f90/examples/xperiod.f90")
        exe = root / "reference.exe"

        def run(*cmd):
            return subprocess.run(cmd, cwd=root, capture_output=True, timeout=150)

        b = run(args.gnu, "-std=legacy", "-O0", "-fwrapv", "-fcheck=all", *sources, "-o", exe)
        assert b.returncode == 0, b
        ref = run(exe)
        assert ref.returncode == 0, ref
        ffort = args.candidate.resolve()
        checked = run(ffort, "--check", *sources)
        assert checked.returncode == 0, checked
        cand = run(ffort, "--wrap-int32", "--max-steps", "10000000", *sources)
        assert cand.returncode == 0, cand
        assert observations(cand.stdout) == observations(ref.stdout), (cand, ref)
        print("PASS unchanged XPERIOD: 180 bins, peak 38, probability and all 11 printed rows agree")


if __name__ == "__main__":
    main()
