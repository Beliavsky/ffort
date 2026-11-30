"""Compare unchanged Numerical Recipes ODE routines with a checked gfortran build."""
import argparse
from pathlib import Path
import subprocess
import tempfile

from nr90_reference import extract

RK4 = """program check_rk4
    use nrtype
    use nr, only: rk4
    implicit none
    interface
        subroutine derivs(x,y,dydx)
            use nrtype
            implicit none
            real(sp), intent(in) :: x
            real(sp), intent(in) :: y(:)
            real(sp), intent(out) :: dydx(:)
        end subroutine
    end interface
    real(sp) :: y(2), dy(2), z(2), x, h
    x = 0.5_sp
    h = 0.125_sp
    y = [1.0_sp, 2.0_sp]
    dy = x - 2.0_sp*y
    call rk4(y,dy,x,h,z,derivs)
    if (any(y /= [1.0_sp, 2.0_sp])) error stop 1
    print '(2es16.8)', z
    call rk4(y,dy,x,-h,z,derivs)
    if (any(y /= [1.0_sp, 2.0_sp])) error stop 2
    print '(2es16.8)', z
end program
subroutine derivs(x,y,dydx)
    use nrtype
    implicit none
    real(sp), intent(in) :: x
    real(sp), intent(in) :: y(:)
    real(sp), intent(out) :: dydx(:)
    dydx = x - 2.0_sp*y
end subroutine
"""

STOERM = """program check_stoerm
    use nrtype
    use nr, only: stoerm
    implicit none
    interface
        subroutine acceleration(t,y,dy)
            use nrtype
            real(sp), intent(in) :: t
            real(sp), intent(in) :: y(:)
            real(sp), intent(out) :: dy(:)
        end subroutine
    end interface
    real(sp) :: y(4),acc(4),z(4)
    y = [3.0_sp,-2.0_sp,1.0_sp,3.0_sp]
    acc(1)=2.0_sp
    acc(2)=-4.0_sp
    z=99.0_sp
    call stoerm(y,acc,1.0_sp,0.5_sp,2,z,acceleration)
    if (any(z /= [3.75_sp,-1.0_sp,2.0_sp,1.0_sp])) error stop 1
    print '(4f8.3)', z
    z=99.0_sp
    call stoerm(y,acc,1.0_sp,-0.5_sp,2,z,acceleration)
    if (any(z /= [2.75_sp,-4.0_sp,0.0_sp,5.0_sp])) error stop 2
    if (any(y /= [3.0_sp,-2.0_sp,1.0_sp,3.0_sp])) error stop 3
    print '(4f8.3)', z
end program
subroutine acceleration(t,y,dydx)
    use nrtype
    implicit none
    real(sp), intent(in) :: t
    real(sp), intent(in) :: y(:)
    real(sp), intent(out) :: dydx(:)
    dydx(1)=2.0_sp
    dydx(2)=-4.0_sp
end subroutine
"""


MMID = """program check_mmid
    use nrtype
    use nr, only: mmid
    implicit none
    interface
        subroutine rhs(t,y,dy)
            use nrtype
            real(sp), intent(in) :: t
            real(sp), intent(in) :: y(:)
            real(sp), intent(out) :: dy(:)
        end subroutine
    end interface
    real(sp) :: y(2),dydx(2),z(2)
    y=[1.0_sp,2.0_sp]
    dydx=2.0_sp
    call mmid(y,dydx,1.0_sp,0.5_sp,4,z,rhs)
    if (any(z /= [2.0_sp,3.0_sp])) error stop 1
    print '(2f8.3)', z
    call mmid(y,dydx,1.0_sp,-0.5_sp,4,z,rhs)
    if (any(z /= [0.0_sp,1.0_sp])) error stop 2
    if (any(y /= [1.0_sp,2.0_sp])) error stop 3
    print '(2f8.3)', z
end program
subroutine rhs(t,y,dy)
    use nrtype
    implicit none
    real(sp), intent(in) :: t
    real(sp), intent(in) :: y(:)
    real(sp), intent(out) :: dy(:)
    dy=2.0_sp
end subroutine
"""

RKQS = """program check_rkqs
    use nrtype
    use nr, only: rkqs
    implicit none
    interface
        subroutine rhs(t,y,dy)
            use nrtype
            real(sp), intent(in) :: t
            real(sp), intent(in) :: y(:)
            real(sp), intent(out) :: dy(:)
        end subroutine
    end interface
    real(sp) :: t,y(2),dydx(2),scale(2),done,next
    y=[2.0_sp,-3.0_sp]
    scale=[1.0_sp,2.0_sp]
    dydx=0.0_sp
    t=1.0_sp
    call rkqs(y,dydx,t,0.25_sp,1.0e-4_sp,scale,done,next,rhs)
    if (any(y /= [2.0_sp,-3.0_sp])) error stop 1
    if (t/=1.25_sp.or.done/=0.25_sp.or.next/=1.25_sp) error stop 2
    print '(5f8.3)', y,t,done,next
    t=1.0_sp
    call rkqs(y,dydx,t,-0.25_sp,1.0e-4_sp,scale,done,next,rhs)
    if (any(y /= [2.0_sp,-3.0_sp])) error stop 3
    if (t/=0.75_sp.or.done/=-0.25_sp.or.next/=-1.25_sp) error stop 4
    print '(5f8.3)', y,t,done,next
end program
subroutine rhs(t,y,dy)
    use nrtype
    implicit none
    real(sp), intent(in) :: t
    real(sp), intent(in) :: y(:)
    real(sp), intent(out) :: dy(:)
    dy=0.0_sp
end subroutine
"""


RKQS_RETRY = """program check_rkqs
    use nrtype
    use nr, only: rkqs
    implicit none
    interface
        subroutine rhs(t,y,dy)
            use nrtype
            real(sp), intent(in) :: t
            real(sp), intent(in) :: y(:)
            real(sp), intent(out) :: dy(:)
        end subroutine
    end interface
    real(sp) :: t,y(2),dydx(2),scale(2),done,next
    y=[2.0_sp,-3.0_sp]
    scale=[1.0_sp,2.0_sp]
    t=1.0_sp
    dydx=t-2.0_sp*y
    call rkqs(y,dydx,t,1.0_sp,1.0e-6_sp,scale,done,next,rhs)
    if (done<=0.0_sp.or.done>=1.0_sp.or.t/=1.0_sp+done) error stop 1
    print '(5es16.8)', y,t,done,next
    t=1.0_sp
    y=[2.0_sp,-3.0_sp]
    dydx=t-2.0_sp*y
    call rkqs(y,dydx,t,-1.0_sp,1.0e-6_sp,scale,done,next,rhs)
    if (done>=0.0_sp.or.done<=-1.0_sp.or.t/=1.0_sp+done) error stop 2
    print '(5es16.8)', y,t,done,next
end program
subroutine rhs(t,y,dy)
    use nrtype
    implicit none
    real(sp), intent(in) :: t
    real(sp), intent(in) :: y(:)
    real(sp), intent(out) :: dy(:)
    dy=t-2.0_sp*y
end subroutine
"""


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("archive", type=Path)
    parser.add_argument("--candidate", required=True, type=Path)
    parser.add_argument("--gnu", required=True)
    args = parser.parse_args()
    candidate = args.candidate.resolve()
    with tempfile.TemporaryDirectory(prefix="nr90-ode-") as tmp:
        root = Path(tmp)
        extract(args.archive.resolve(), root)
        recipes = root / "f90" / "recipes"
        common = [recipes / (name + ".f90") for name in ("nrtype", "nrutil", "nr")]
        driver = root / "driver.f90"
        exe = root / "reference.exe"

        def run(*command, expected_error=None):
            result = subprocess.run(command, cwd=root, capture_output=True, timeout=150)
            if expected_error is None:
                assert result.returncode == 0 and not result.stderr, result
            else:
                assert result.returncode != 0 and expected_error in result.stderr, result
            return result.stdout

        stock = root / "f90" / "examples" / "xstoerm.f90"
        stock_sources = [*common, recipes / "stoerm.f90", stock]
        run(args.gnu, "-O0", "-fcheck=all", "-ffpe-trap=invalid,zero,overflow", *stock_sources, "-o", exe)
        expected = run(exe)
        assert len(expected.splitlines()) > 10, expected
        run(candidate, "--check", *stock_sources)
        assert run(candidate, *stock_sources) == expected
        print("PASS: unmodified XSTOERM example matches gfortran byte for byte")

        for name, code in (("rk4", RK4), ("stoerm", STOERM), ("mmid", MMID), ("rkqs", RKQS), ("rkqs", RKQS_RETRY)):
            recipe = recipes / (name + ".f90")
            source = [*common, *([recipes / "rkck.f90"] if name == "rkqs" else []), recipe, driver]
            driver.write_text(code)
            run(args.gnu, "-O0", "-fcheck=all", "-ffpe-trap=invalid,zero,overflow", *source, "-o", exe)
            expected = run(exe)
            assert len(expected.splitlines()) == 2, expected
            run(candidate, "--check", *source)
            assert run(candidate, *source) == expected
            print(f"PASS: unchanged {name.upper()} matches gfortran for positive and negative steps")
            if name == "rk4":
                driver.write_text(code.replace("x,h,z,derivs", "x,h,y,derivs", 1))
                run(candidate, "--check", *source, expected_error=b"writable arguments")
            elif name == "stoerm":
                # INTENT(OUT) must invalidate the initially filled result.
                # STOERM normally consumes only the defined prefix.
                modified = root / "undefined_tail.f90"
                original = recipe.read_text()
                marker = "h2*yout(1:neqn)"
                assert original.count(marker) == 1
                modified.write_text(original.replace(marker, "h2*yout(neqn1:nv)"))
                run(candidate, "--check", *common, modified, driver)
                run(candidate, *common, modified, driver, expected_error=b"read of uninitialized array element yout")


if __name__ == "__main__":
    main()
