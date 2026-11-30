! Focused complex-number acceptance test.
program abs_scaled
use iso_fortran_env, only: real64
implicit none
real(real64) :: x, magnitude
complex(real64) :: z
x = huge(1.0_real64)/4
z = cmplx(x,x,kind=real64)
magnitude = abs(z)
if (abs(magnitude/x-sqrt(2.0_real64)) > 1.e-14_real64) error stop 1
x = tiny(1.0_real64)*4
z = cmplx(x,x,kind=real64)
magnitude = abs(z)
if (abs(magnitude/x-sqrt(2.0_real64)) > 1.e-14_real64) error stop 2
print *, 'PASS'
end program abs_scaled
