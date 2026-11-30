"""Check seed-6 tail refill, empty compaction and cached GASDEV vector output."""
import argparse
from pathlib import Path
import subprocess
import tempfile

from nr90_reference import extract

PROBE = """
program gasdev_replay
    use nrtype, only: sp
    use nr, only: gasdev
    use ran_state, only: ran_seed
    implicit none
    real(sp) :: a(4), b(4)
    integer :: seeds_before(25), seeds_after(25), n
    call ran_seed(sequence=6)
    call gasdev(a)
    call ran_seed(size=n)
    if(n/=25)error stop 1
    call ran_seed(get=seeds_before)
    call gasdev(b)
    call ran_seed(get=seeds_after)
    if(any(seeds_before/=seeds_after))error stop 2
    print '(4e18.10)',a
    print '(4e18.10)',b
    print '(25i15)',seeds_before
    print '(25i15)',seeds_after
end program
"""

SCALAR_PROBE = """
program scalar_gasdev
    use nrtype, only: sp
    use nr, only: gasdev
    use ran_state, only: ran_seed
    implicit none
    real(sp) :: samples(8), draw
    integer :: j
    call ran_seed(sequence=1976)
    do j=1,size(samples)
        call gasdev(draw)
        samples(j)=draw
    end do
    print '(8e18.10)', samples
end program
"""


EXPECTED_TAIL = [
    1633244614, 39762996, 690889287, 905189584,
    1727494941, 1493977549, 1885579938, 1226332985,
    450754003, 2022141701, 1926151202, 1184069649,
    -1820679041, -188152455, 599246397, -1270616741,
    -1315435384, 1317064741, 399422581, -751041753,
]
EXPECTED_NORMALS = [
    0.07646273, 1.10411882, 1.43485940, 1.61962581,
    0.76123232, -0.63043916, 0.40391991, -0.06092957,
]


def main():
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("archive", type=Path)
    cli.add_argument("--gnu", required=True)
    cli.add_argument("--candidate", type=Path)
    args = cli.parse_args()
    with tempfile.TemporaryDirectory(prefix="nr90-gasdev-") as work:
        root = Path(work)
        extract(args.archive.resolve(), root)
        recipes = root / "f90/recipes"
        source = root / "probe.f90"
        source.write_text(PROBE, encoding="ascii")
        originals = [recipes / (name + ".f90") for name in ("nrtype", "nrutil", "nr", "gasdev", "ran_state", "ran1")]
        exe = root / "gnu.exe"

        def run(*argv):
            return subprocess.run(argv, cwd=root, capture_output=True, timeout=60)

        built = run(args.gnu, "-std=legacy", "-O0", "-fwrapv", "-fcheck=all", *originals, source, "-o", exe)
        assert built.returncode == 0, built
        gnu = run(exe)
        assert gnu.returncode == 0, gnu
        lines = gnu.stdout.splitlines()
        assert [len(line.split()) for line in lines] == [4, 4, 25, 25], gnu
        seeds = [int(x) for x in lines[2].split()]
        assert seeds == [int(x) for x in lines[3].split()], gnu
        assert [x for j,x in enumerate(seeds) if j%5] == EXPECTED_TAIL, gnu
        actual = [float(x) for line in lines[:2] for x in line.split()]
        assert all(abs(x-y)<2e-7 for x,y in zip(actual,EXPECTED_NORMALS)), gnu
        if args.candidate:
            candidate = run(args.candidate.resolve(), "--wrap-int32", *originals, source)
            assert candidate.returncode == 0 and candidate.stdout == gnu.stdout, (gnu,candidate)
        print("PASS unchanged GASDEV seed-6 state and cached vector",
              "(GNU and FortFront)" if args.candidate else "(GNU reference only)")

        source.write_text(SCALAR_PROBE, encoding="ascii")
        built = run(args.gnu, "-std=legacy", "-O0", "-fwrapv", "-fcheck=all", *originals, source, "-o", exe)
        assert built.returncode == 0, built
        gnu = run(exe)
        assert gnu.returncode == 0 and len(gnu.stdout.split()) == 8, gnu
        if args.candidate:
            candidate = run(args.candidate.resolve(), "--wrap-int32", *originals, source)
            assert candidate.returncode == 0 and candidate.stdout == gnu.stdout, (gnu,candidate)
        print("PASS unchanged GASDEV eight scalar draws",
              "(GNU and FortFront)" if args.candidate else "(GNU reference only)")



if __name__ == "__main__":
    main()
