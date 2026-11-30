"""Compare unchanged AMEBSA trials, best tracking and mixed RNG replay."""
import argparse
from pathlib import Path
import subprocess
import tempfile

from nr90_reference import extract


DRIVER = """program two_trials
    use nr, only: amebsa, ran1
    use ran_state, only: ran_seed
    implicit none
    interface
        function objective(point)
            use nrtype
            implicit none
            real(sp), intent(in) :: point(:)
            real(sp) :: objective
        end function
    end interface
    real :: p(3,2), y(3), pb(2), yb, scalar, vector(3), temptr
    integer :: iter, i, mode
    read (*,*) mode
    call ran_seed(sequence=64)
    if (mode == 1) then
        p = reshape([8.0, 2.0, 4.0, 2.0, 4.0, 6.0], [3,2])
        y = [68.0, 20.0, 52.0]
        pb = -100.0
        yb = 10000.0
        iter = 10
        temptr = 0.0
        call amebsa(p, y, pb, yb, 1.0, objective, iter, temptr)
        write (*, '(i0)') iter
        do i=1,3
            write (*, '(3f8.2)') p(i,1), p(i,2), y(i)
        end do
        write (*, '(3f8.2)') pb, yb
    else
        call ran1(vector)
        call ran1(scalar)
        call ran1(scalar)
        call ran1(vector)
    end if
    call ran1(scalar)
    call ran1(vector)
    write (*, '(4es17.8)') scalar, vector
end program

function objective(p)
    use nrtype
    implicit none
    real(sp), intent(in) :: p(:)
    real(sp) :: objective
    objective = sum(p**2)
end function
"""
VALUES = b"8 2.00 4.00 20.00 5.50 3.50 42.50 4.00 6.00 52.00 5.50 3.50 42.50".split()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("archive", type=Path)
    parser.add_argument("--candidate", required=True, type=Path)
    parser.add_argument("--gnu", required=True)
    args = parser.parse_args()
    with tempfile.TemporaryDirectory(prefix="nr90-amebsa-") as tmp:
        root = Path(tmp)
        extract(args.archive.resolve(), root)
        files = [root / "f90" / "recipes" / (name + ".f90")
                 for name in ("nrtype", "nrutil", "nr", "ran_state", "ran1", "amebsa")]
        driver = root / "driver.f90"
        driver.write_text(DRIVER)
        files.append(driver)
        exe = root / "reference"

        def run(*argv, data=b""):
            r = subprocess.run(argv, cwd=root, capture_output=True, input=data, timeout=120)
            assert r.returncode == 0 and not r.stderr, r
            return r.stdout.split()

        run(args.gnu, "-O0", "-fwrapv", "-fcheck=all", "-ffpe-trap=invalid,zero,overflow", *files, "-o", exe)
        gnu_trials = run(exe, data=b"1\n")
        gnu_replay = run(exe, data=b"0\n")
        assert gnu_trials[:-4] == VALUES and gnu_trials[-4:] == gnu_replay
        ffort = args.candidate.resolve()
        run(ffort, "--check", *files)
        trials = run(ffort, "--wrap-int32", *files, data=b"1\n")
        replay = run(ffort, "--wrap-int32", *files, data=b"0\n")
        assert trials == gnu_trials and replay == gnu_replay, (trials, replay, gnu_trials, gnu_replay)
        print("PASS: unchanged AMEBSA two-trial result and mixed RNG replay match gfortran")


if __name__ == "__main__":
    main()
