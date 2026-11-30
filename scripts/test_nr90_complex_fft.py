"""Check unchanged single- and double-precision FOUR1/FOURROW in a local NR90 ZIP."""

import argparse
from pathlib import Path
import subprocess
import tempfile

from nr90_reference import extract


# Only the test harness is in this distribution. The archive supplies all
# modules, interface prototypes and procedure implementations privately.
FFT = """
program fft_probe
    use nrtype, only: sp, dp
    use nr, only: four1, twofft
    implicit none
    integer,parameter :: n=32
    integer :: i
    complex(sp) :: x(n), original(n), first_fft(n), second_fft(n)
    real(sp) :: first(n),second(n)
    complex(dp) :: y(n), original8(n)
    x=cmplx(0.0_sp,0.0_sp)
    x(1)=cmplx(2.0_sp,-1.0_sp)
    y=cmplx(0.0_dp,0.0_dp,kind=dp)
    y(1)=cmplx(3.0_dp,2.0_dp,kind=dp)
    call four1(x,1)
    call four1(y,1)
    if(any(abs(x-cmplx(2.0_sp,-1.0_sp))>1.0e-5_sp)) error stop 1
    if(any(abs(y-cmplx(3.0_dp,2.0_dp,kind=dp))>1.0e-12_dp)) error stop 2
    do i=1,n
        original(i)=cmplx(real(i,sp)/n,real(mod(i,5),sp)/3.0_sp)
        original8(i)=cmplx(real(i,dp)/n,real(mod(i,5),dp)/3.0_dp,kind=dp)
    end do
    x=original
    y=original8
    call four1(x,1)
    call four1(x,-1)
    call four1(y,1)
    call four1(y,-1)
    if(any(abs(x/n-original)>2.0e-5_sp)) error stop 3
    if(any(abs(y/n-original8)>1.0e-12_dp)) error stop 4
    first=0.0_sp; second=0.0_sp
    first(1)=2.0_sp; second(1)=-3.0_sp
    call twofft(first,second,first_fft,second_fft)
    if(any(abs(first_fft-cmplx(2.0_sp,0.0_sp))>1.0e-5_sp)) error stop 5
    if(any(abs(second_fft-cmplx(-3.0_sp,0.0_sp))>1.0e-5_sp)) error stop 6
    print '(i4)',n
end program
"""

def main():
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("archive", type=Path)
    cli.add_argument("--candidate", required=True, type=Path)
    cli.add_argument("--gnu", default="gfortran")
    args = cli.parse_args()
    with tempfile.TemporaryDirectory(prefix="nr90-fft-") as tmp:
        wd = Path(tmp)
        extract(args.archive.resolve(), wd)
        recipes = wd / "f90/recipes"
        common = [recipes / (name + ".f90") for name in ("nrtype", "nrutil", "nr")]

        def run(*argv):
            return subprocess.run(argv, cwd=wd, capture_output=True, text=True, timeout=60)

        probe = wd / "check_fft.f90"
        probe.write_text(FFT, encoding="ascii")
        sources = common + [recipes / (part + ".f90") for part in ("four1", "fourrow", "twofft")] + [probe]
        exe = wd / "fft-reference.exe"
        built = run(args.gnu, "-std=legacy", "-fcheck=all", "-fwrapv", *sources, "-o", exe)
        assert built.returncode == 0, built
        g, f = run(exe), run(args.candidate.resolve(), *sources)
        assert g.returncode == f.returncode == 0, (g, f)
        assert g.stdout == f.stdout and f.stdout.split() == ["32"], (g, f)
        print("PASS unchanged FOUR1/FOURROW (both kinds) and TWOFFT: impulse transforms and round trips")


if __name__ == "__main__":
    main()
