"""Run the unchanged Numerical Recipes F90 XVEGAS example with non-EOF input."""
import argparse
import math
from pathlib import Path
import subprocess
import tempfile

from nr90_reference import extract


def results(stdout):
    lines = stdout.decode("ascii").splitlines()
    assert any(line.strip() == "NORMAL COMPLETION" for line in lines), lines
    tuples = [tuple(float(x.replace("D", "E")) for x in line.split()[-3:])
              for line in lines if "Integral, Standard Dev., Chi-sq." in line]
    assert len(tuples) == 2, lines
    return tuples


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("archive", type=Path)
    p.add_argument("--candidate", required=True, type=Path)
    p.add_argument("--gnu", required=True)
    args = p.parse_args()
    with tempfile.TemporaryDirectory(prefix="nr90-xvegas-") as tmp:
        root = Path(tmp)
        extract(args.archive.resolve(), root)
        f90 = root / "f90"
        sources = [f90 / "recipes" / (k + ".f90") for k in
                   ("nrtype", "nrutil", "nr", "ran_state", "vegas", "ran1")]
        sources.append(f90 / "examples" / "xvegas.f90")
        exe = root / "gnu.exe"

        def run(*command, data=b""):
            return subprocess.run(command, cwd=root, capture_output=True, input=data, timeout=90)

        ff = args.candidate.resolve()
        check = run(ff, "--check", *sources)
        assert check.returncode == 0 and not check.stderr, check
        built = run(args.gnu, "-O0", "-fwrapv", "-fcheck=all",
                    "-ffpe-trap=invalid,zero,overflow", *sources, "-o", exe)
        assert built.returncode == 0, built
        data = b"2 0.5 18 1 -1\n"
        reference = run(exe, data=data)
        actual = run(ff, "--wrap-int32", "--max-steps", "10000000", *sources, data=data)
        assert actual.returncode == reference.returncode == 0, (actual, reference)
        assert not actual.stderr and not reference.stderr, (actual, reference)
        for actual_row, gnu_row in zip(results(actual.stdout), results(reference.stdout)):
            assert all(math.isclose(x, y, rel_tol=1.0e-6, abs_tol=2.0e-12)
                       for x, y in zip(actual_row, gnu_row)), (actual_row, gnu_row)
        print("PASS: unchanged XVEGAS calculations and completion match gfortran")


if __name__ == "__main__":
    main()
