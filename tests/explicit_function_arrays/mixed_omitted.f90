module m
implicit none
contains
  complex function gather(a,b,c,d,e) result(r)
    integer ::  a(2)
    real(8) ::  b(2,2)
    logical ::  c(2,2,2)
    character(2) ::  d(2,2,2)
    complex ::  e(2,2)
    r = e(1,2) + a(2) + b(2,1)
    if (c(1,2,1) .and. d(2,1,2) == 'ok') r = r + 1
  end function
end module
program test
use m
implicit none
integer :: a(2)
real(8) :: b(2,2)
logical :: c(2,2,2)
character(2) :: d(2,2,2)
complex :: e(2,2), z
a(2)=3
b(2,1)=2
c(1,2,1)=.true.
d(2,1,2)='ok'
e(1,2)=(4.0,7.0)
z=gather(a,b,c,d,e)
if (real(z)/=10.0.or.aimag(z)/=7.0) stop 1
print *, 'mixed ok'
end program
