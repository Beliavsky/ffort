! Focused complex-number acceptance test.
program division_scaled
use iso_fortran_env, only: real64
implicit none
real(real64) :: x
complex(real64) :: z, w
x = huge(1.0_real64)/4
z = cmplx(x,x,kind=real64)
w = cmplx(x,-x,kind=real64)
if (abs(z/w-cmplx(0.0_real64,1.0_real64,kind=real64)) > 1.e-14_real64) error stop 1
x = tiny(1.0_real64)*4
z = cmplx(x,x,kind=real64)
w = cmplx(x,-x,kind=real64)
if (abs(z/w-cmplx(0.0_real64,1.0_real64,kind=real64)) > 1.e-14_real64) error stop 2
print *, 'PASS'
end program division_scaled
