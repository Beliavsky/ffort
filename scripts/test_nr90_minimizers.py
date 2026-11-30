"""Differential tests for unchanged Numerical Recipes scalar minimizer drivers."""
import argparse
from pathlib import Path
import subprocess
import tempfile

from nr90_reference import extract

RECIPES = {
    "xmnbrak": ("bessj0", "mnbrak"),
    "xbrent": ("bessj0", "bessj1", "brent", "mnbrak"),
    "xdbrent": ("bessj0", "bessj1", "dbrent", "mnbrak"),
    "xgolden": ("golden", "bessj0", "bessj1", "mnbrak"),
}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("archive", type=Path)
    parser.add_argument("--candidate", required=True, type=Path)
    parser.add_argument("--gnu", required=True)
    parser.add_argument("--case", choices=tuple(RECIPES), action="append")
    parser.add_argument("--timeout", type=int, default=300)
    args = parser.parse_args()
    with tempfile.TemporaryDirectory(prefix="nr90-minimizers-") as tmp:
        root = Path(tmp)
        extract(args.archive.resolve(), root)
        f90 = root / "f90"
        candidate = args.candidate.resolve()

        def run(*argv, success=True):
            result = subprocess.run(argv, cwd=root, capture_output=True, timeout=args.timeout)
            if success:
                assert result.returncode == 0 and not result.stderr, result
            else:
                assert result.returncode != 0 and result.stderr, result
            return result.stdout.replace(b"\r\n", b"\n")

        for case in args.case or RECIPES:
            names = ("nrtype", "nrutil", "nr", *RECIPES[case])
            sources = [f90 / "recipes" / (name + ".f90") for name in names]
            sources.append(f90 / "examples" / (case + ".f90"))
            ref = root / (case + ".exe")
            run(args.gnu, "-O0", "-fcheck=all", "-ffpe-trap=invalid,zero,overflow", *sources, "-o", ref)
            expected = run(ref)
            assert len(expected.splitlines()) >= 10, case
            run(candidate, "--check", *sources)
            actual = run(candidate, *sources)
            assert actual == expected, (case, expected, actual)
            print(f"PASS: unchanged {case} agrees byte for byte with gfortran", flush=True)
            if case == "xmnbrak":
                # A saved polynomial coefficient array can be read, not
                # modified, by a callback whose body is admitted as readonly.
                src = sources[3]
                content = src.read_text()
                marker = "if (abs(x) < 8.0) then"
                assert marker in content
                bad = root / "mutating_objective.f90"
                bad.write_text(content.replace(marker, "p(1)=p(1)+1.0_dp\n\t" + marker, 1))
                run(candidate, "--check", *sources[:3], bad, *sources[4:], success=False)
                # External effectful bodies may be ordinary functions,
                # but cannot be selected as these readonly callbacks.
                bad.write_text(content.replace(marker, "print *, x\n\t" + marker, 1))
                run(candidate, "--check", *sources[:3], bad, *sources[4:], success=False)


if __name__ == "__main__":
    main()
