! Focused complex-number acceptance test.
program elementary_intrinsics
use iso_fortran_env, only: real64
implicit none
real(real64), parameter :: tol=1.e-13_real64
real(real64) :: pi
complex(real64) :: z, imaginary_unit
pi = acos(-1.0_real64)
imaginary_unit = cmplx(0.0_real64,1.0_real64,kind=real64)
if (abs(exp(imaginary_unit*pi)+1) > tol) error stop 1
if (abs(sin(imaginary_unit)-imaginary_unit*sinh(1.0_real64)) > tol) error stop 2
if (abs(cos(imaginary_unit)-cosh(1.0_real64)) > tol) error stop 3
z = cmplx(3.0_real64,4.0_real64,kind=real64)
if (abs(sqrt(z)-cmplx(2.0_real64,1.0_real64,kind=real64)) > tol) error stop 4
if (abs(log(z)-cmplx(log(5.0_real64),atan2(4.0_real64,3.0_real64),kind=real64)) > tol) error stop 5
print *, 'PASS'
end program elementary_intrinsics
