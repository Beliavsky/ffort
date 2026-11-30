! Focused complex-number acceptance test.
program negative_real_branch
use iso_fortran_env, only: real64
implicit none
real(real64), parameter :: tol=1.e-13_real64
real(real64) :: pi
complex(real64) :: z
pi = acos(-1.0_real64)
z = cmplx(-4.0_real64,0.0_real64,kind=real64)
if (abs(sqrt(z)-cmplx(0.0_real64,2.0_real64,kind=real64)) > tol) error stop 1
if (abs(log(z)-cmplx(log(4.0_real64),pi,kind=real64)) > tol) error stop 2
print *, 'PASS'
end program negative_real_branch
