"""Compare original equal, unequal, and paired t tests on deterministic arrays."""
import argparse
from pathlib import Path
import subprocess
import tempfile

from nr90_reference import extract

PROBE = """
program witness
    use nr, only: ttest,tutest,tptest
    implicit none
    real :: data1(5),data2(5),t,p
    data1=[1.,3.,4.,8.,9.]
    data2=[2.,6.,9.,10.,14.]
    call ttest(data1,data2,t,p)
    print '(2f16.8)',t,p
    call tutest(data1,data2,t,p)
    print '(2f16.8)',t,p
    call tptest(data1,data2,t,p)
    print '(2f16.8)',t,p
end program
"""

EXPECTED = [
    [b"-1.27088225", b"0.23947829"],
    [b"-1.27088225", b"0.24206525"],
    [b"-3.99999905", b"0.01613010"],
]


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("archive", type=Path)
    p.add_argument("--gnu", required=True)
    p.add_argument("--candidate", type=Path)
    p.add_argument("--full-drivers", action="store_true", help="also run the four original RNG-driven examples")
    args = p.parse_args()
    with tempfile.TemporaryDirectory(prefix="nr90-ttests-") as work:
        root = Path(work)
        extract(args.archive.resolve(), root)
        recipes = root / "f90/recipes"
        names = ("nrtype", "nrutil", "nr", "avevar", "betacf", "betai", "gammln", "ttest", "tutest", "tptest")
        original = [recipes / (name + ".f90") for name in names]
        src = root / "witness.f90"
        exe = root / "reference.exe"
        src.write_text(PROBE, encoding="ascii")

        def run(*command, timeout=60):
            return subprocess.run(command, cwd=root, capture_output=True, timeout=timeout)

        ref = run(args.gnu, "-std=legacy", "-O0", "-fcheck=all", *original, src, "-o", exe)
        assert ref.returncode == 0, ref
        ref = run(exe)
        assert ref.returncode == 0, ref
        assert [row.split() for row in ref.stdout.splitlines()] == EXPECTED, ref
        if args.candidate:
            cand = run(args.candidate.resolve(), *original, src)
            assert cand.returncode == 0 and cand.stdout == ref.stdout, (cand, ref)
        print("PASS original TTEST, TUTEST and TPTEST using AVEVAR",
              "(GNU and FortFront)" if args.candidate else "(GNU reference only)")

        if args.full_drivers:
            common = ("nrtype", "nrutil", "nr", "avevar", "betacf", "betai", "gammln", "gasdev", "ran_state")
            examples = root / "f90/examples"
            for routine in ("ttest", "tutest", "tptest", "ftest"):
                driver = examples / ("x" + routine + ".f90")
                sources = [recipes / (name + ".f90") for name in (*common, routine, "ran1")] + [driver]
                build = run(args.gnu, "-std=legacy", "-O0", "-fwrapv", "-fcheck=all", *sources, "-o", exe)
                assert build.returncode == 0, build
                ref = run(exe)
                assert ref.returncode == 0 and ref.stdout, ref
                if args.candidate:
                    cand = run(args.candidate.resolve(), "--wrap-int32", "--max-steps", "10000000", *sources, timeout=180)
                    assert cand.returncode == 0 and cand.stdout == ref.stdout, (cand, ref)
                print(f"PASS unchanged {driver.stem.upper()} ({len(ref.stdout)} bytes)",
                      "(GNU and FortFront, wrap mode)" if args.candidate else "(GNU reference only)")


if __name__ == "__main__":
    main()
