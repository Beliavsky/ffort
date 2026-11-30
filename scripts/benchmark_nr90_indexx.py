"""Time the unchanged real INDEXx on 3,000 unique deterministic keys."""
import argparse
from pathlib import Path
import statistics
import subprocess
import tempfile
import time

from nr90_reference import extract


SOURCE = """program witness
    use nr, only: indexx
    implicit none
    integer, parameter :: n = 3000
    real :: r(n)
    integer :: i, indices(n)
    do i=1,n
        r(i)=real(mod(i*19,n+1))
    end do
    print '(a)', 'before INDEXx'
    call indexx(r,indices)
    print '(4i8)', indices(1),indices(n),sum(indices),int(sum(r))
    do i=2,n
        if (r(indices(i))<=r(indices(i-1))) error stop 1
    end do
end program
"""


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("archive", type=Path)
    parser.add_argument("--candidate", type=Path, required=True)
    parser.add_argument("--baseline", type=Path)
    parser.add_argument("--repeat", type=int, default=1, choices=range(1, 6))
    args = parser.parse_args()
    with tempfile.TemporaryDirectory(prefix="nr90-indexx-bench-") as work:
        root = Path(work)
        extract(args.archive.resolve(), root)
        recipes = root / "f90/recipes"
        src = root / "witness.f90"
        src.write_text(SOURCE, encoding="ascii")
        files = [recipes / (name + ".f90") for name in ("nrtype", "nrutil", "nr", "indexx")] + [src]
        expect = [pow(19, -1, 3001), (-pow(19, -1, 3001)) % 3001, 4501500, 4501500]
        times = {}
        for label, exe in (("baseline", args.baseline), ("candidate", args.candidate)):
            if exe is None:
                continue
            times[label] = []
            for _ in range(args.repeat):
                start = time.perf_counter()
                p = subprocess.run([exe.resolve(), "--max-steps", "20000000", *files],
                                   cwd=root, capture_output=True, timeout=300)
                times[label].append(time.perf_counter() - start)
                assert p.returncode == 0, p
                assert p.stdout.splitlines()[0] == b"before INDEXx", p
                assert list(map(int, p.stdout.splitlines()[1].split())) == expect, (p, expect)
            print(f"{label}: median {statistics.median(times[label]):.2f} s over {args.repeat} trial(s)")
        if "baseline" in times:
            print(f"baseline/candidate: {statistics.median(times['baseline']) / statistics.median(times['candidate']):.2f}x")


if __name__ == "__main__":
    main()
