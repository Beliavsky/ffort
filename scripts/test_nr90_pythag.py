"""Probe the unchanged SP and DP PYTHAG implementations in a local NR90 ZIP."""

import argparse
from pathlib import Path
import subprocess
import tempfile

from nr90_reference import extract


# Only the test harness is in this distribution. The archive supplies all
# modules, interface prototypes and procedure implementations privately.
PROBE = """
program check_pythag
    use nrtype, only: sp, dp
    use nr, only: pythag
    implicit none
    real(sp) :: small, large
    real(dp) :: tiny_dp, huge_dp

    small = 2.0_sp**(-100)
    large = 2.0_sp**100
    tiny_dp = 2.0_dp**(-800)
    huge_dp = 2.0_dp**800
    if (pythag(3*small,4*small) /= 5*small) error stop 1
    if (pythag(b=4*large,a=3*large) /= 5*large) error stop 2
    if (pythag(3*tiny_dp,b=4*tiny_dp) /= 5*tiny_dp) error stop 3
    if (pythag(3*huge_dp,4*huge_dp) /= 5*huge_dp) error stop 4
    ! 0x40f9ed90, one ULP below a double-precision calculation rounded once.
    if (pythag(6.0_sp,5.0_sp) /= 7.81024932861328125_sp) error stop 5
    if (pythag(0.0_dp,0.0_dp) /= 0.0_dp) error stop 6
    call test_local_pythag
    print *, 12345
end program

subroutine test_local_pythag
    use nrtype, only: dp
    use nr, only: pythag
    implicit none
    if (pythag(4.0_dp,3.0_dp) /= 5.0_dp) error stop 7
end subroutine
"""


def main():
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("archive", type=Path)
    cli.add_argument("--candidate", required=True, type=Path)
    cli.add_argument("--gnu", default="gfortran")
    args = cli.parse_args()
    with tempfile.TemporaryDirectory(prefix="nr90-pythag-") as tmp:
        wd = Path(tmp)
        extract(args.archive.resolve(), wd)
        recipes = wd / "f90/recipes"
        probe = wd / "check_pythag.f90"
        probe.write_text(PROBE, encoding="ascii")
        sources = [recipes / (name + ".f90") for name in ("nrtype", "nrutil", "nr", "pythag")] + [probe]
        exe = wd / "reference.exe"

        def run(*argv):
            return subprocess.run(argv, cwd=wd, capture_output=True, text=True, timeout=60)

        built = run(args.gnu, "-std=legacy", "-fcheck=all", "-fwrapv", *sources, "-o", exe)
        assert built.returncode == 0, built
        g, f = run(exe), run(args.candidate.resolve(), *sources)
        assert g.returncode == f.returncode == 0, (g, f)
        assert g.stdout.split() == f.stdout.split() == ["12345"], (g, f)
        print("PASS unchanged PYTHAG SP and DP, exponent-range and SP-rounding checks, and local USE")


if __name__ == "__main__":
    main()
