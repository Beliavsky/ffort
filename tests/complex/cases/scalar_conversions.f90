! Focused complex-number acceptance test.
program scalar_conversions
use iso_fortran_env, only: real32, real64
implicit none
complex(real32) :: z4
complex(real64) :: z8
real(real64) :: r
z4 = 7
if (z4 /= (7.0,0.0)) error stop 1
z4 = 2.5
if (z4 /= (2.5,0.0)) error stop 2
z8 = cmplx(1.25_real64,-2.5_real64,kind=real64)
z4 = z8
z8 = z4
if (z8 /= cmplx(1.25_real64,-2.5_real64,kind=real64)) error stop 3
r = z8
if (r /= 1.25_real64 .or. int(z8) /= 1) error stop 4
if (real(z8,real64) /= 1.25_real64 .or. aimag(z8) /= -2.5_real64) error stop 5
print *, 'PASS'
end program scalar_conversions
