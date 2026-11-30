"""Compare the supplied archive's unmodified VEGAS and RNG with gfortran."""
import argparse
from pathlib import Path
import subprocess
import tempfile

from nr90_reference import extract


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("archive", type=Path)
    parser.add_argument("--candidate", required=True, type=Path)
    parser.add_argument("--gnu", required=True)
    args = parser.parse_args()

    with tempfile.TemporaryDirectory(prefix="nr90-vegas-constant-") as tmp:
        work = Path(tmp)
        extract(args.archive.resolve(), work)
        recipes = work / "f90" / "recipes"
        sources = [recipes / (name + ".f90") for name in
                   ("nrtype", "nrutil", "nr", "ran_state", "vegas", "ran1")]
        driver = work / "constant.f90"
        driver.write_text("""program witness
    use nrtype, only: sp, i4b
    use nr, only: vegas, ran1
    use ran_state, only: ran_seed, rans
    implicit none
    interface
        function constant_density(pt,wgt)
            use nrtype
            implicit none
            real(sp), dimension(:), intent(in) :: pt
            real(sp), intent(in) :: wgt
            real(sp) :: constant_density
        end function
    end interface
    real(sp) :: region(4), integral, error, chi2, uniform
    integer(i4b) :: after(5), expected(5), observed_rans, i
    region = [1.0_sp,-2.0_sp,3.0_sp,1.0_sp]
    call ran_seed(sequence=17)
    call vegas(region,constant_density,0,18,1,-1,integral,error,chi2)
    observed_rans=rans
    call ran_seed(get=after)
    call ran_seed(sequence=17)
    do i=1,36
        call ran1(uniform)
    end do
    call ran_seed(get=expected)
    print '(3es18.9)', integral,error,chi2
    print '(i14)', observed_rans
    print '(5i14)', after
    if (abs(integral-12.0_sp)>1.0e-5_sp) error stop 'integral'
    if (rans/=observed_rans .or. any(after/=expected)) error stop 'draw state'
end program

function constant_density(pt,wgt)
    use nrtype
    implicit none
    real(sp), dimension(:), intent(in) :: pt
    real(sp), intent(in) :: wgt
    real(sp) :: constant_density
    constant_density=2.0_sp
end function
""", encoding="ascii")
        exe = work / "gnu.exe"

        def run(*cmd):
            return subprocess.run(cmd, cwd=work, capture_output=True, timeout=90)

        ff = args.candidate.resolve()
        check = run(ff, "--check", *sources, driver)
        assert check.returncode == 0, check
        built = run(args.gnu, "-O0", "-fwrapv", "-fcheck=all",
                    "-ffpe-trap=invalid,zero,overflow", *sources, driver, "-o", exe)
        assert built.returncode == 0, built
        expected = run(exe)
        actual = run(ff, "--wrap-int32", "--max-steps", "10000000", *sources, driver)
        assert expected.returncode == actual.returncode == 0, (expected, actual)
        assert expected.stdout == actual.stdout, (expected, actual)
        print("PASS: unchanged VEGAS constant integral and 36-draw RNG state match gfortran")


if __name__ == "__main__":
    main()
