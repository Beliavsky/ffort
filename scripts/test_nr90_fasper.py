"""Compare every printed value from unchanged Numerical Recipes XFASPER."""
import argparse
from pathlib import Path
import subprocess
import tempfile

from nr90_reference import extract


from test_nr90_period import observations


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("archive", type=Path)
    parser.add_argument("--gnu", required=True)
    parser.add_argument("--candidate", type=Path, required=True)
    args = parser.parse_args()
    with tempfile.TemporaryDirectory(prefix="nr90-fasper-") as temp:
        root = Path(temp)
        extract(args.archive.resolve(), root)
        names = ("nrtype", "nrutil", "nr", "avevar", "fasper", "four1", "fourrow",
                 "gasdev", "ran_state", "realft", "ran1")
        sources = [root / "f90/recipes" / (name + ".f90") for name in names]
        sources.append(root / "f90/examples/xfasper.f90")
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
        assert observations(cand.stdout, "FASPER", 37) == observations(ref.stdout, "FASPER", 37), (cand, ref)
        print("PASS unchanged XFASPER: 180 bins, peak 37, probability and all 11 printed rows agree")


if __name__ == "__main__":
    main()
