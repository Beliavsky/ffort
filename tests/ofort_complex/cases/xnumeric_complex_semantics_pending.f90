! Taken from the ofort test suite.
program xnumeric_complex_semantics_pending
use, intrinsic :: iso_fortran_env, only: real32, real64
implicit none
complex(real32) :: single
complex(real64) :: z, w, a(2)
real(real64), parameter :: tol = 1.0e-12_real64
single = cmplx(1.0_real32, 2.0_real32, kind=real32)
z = cmplx(1.0_real64, 2.0_real64, kind=real64)
w = cmplx(3.0_real64, -4.0_real64, kind=real64)
print *, kind(single+w) == real64
print *, abs(z*w - cmplx(11.0_real64, 2.0_real64, kind=real64)) < tol
print *, abs(z/w - cmplx(-0.2_real64, 0.4_real64, kind=real64)) < tol
print *, abs(z**2 - cmplx(-3.0_real64, 4.0_real64, kind=real64)) < tol
print *, abs(z**(-1) - cmplx(0.2_real64, -0.4_real64, kind=real64)) < tol
print *, abs(conjg(z) - cmplx(1.0_real64, -2.0_real64, kind=real64)) < tol
print *, kind(real(z)) == real64, kind(aimag(z)) == real64
a = [z,w]
print *, abs(dot_product(a,a) - cmplx(30.0_real64, 0.0_real64, kind=real64)) < tol
end program xnumeric_complex_semantics_pending
