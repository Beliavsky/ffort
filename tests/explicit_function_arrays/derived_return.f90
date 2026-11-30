module m
implicit none
type :: result_t
  real :: value
end type
contains
  function calc(a) result(r)
    integer :: a(2)
    type(result_t) :: r
    r%value = real(sum(a))
  end function
end module
program checks
use m
implicit none
integer :: a(2)
type(result_t) :: r
a=[3,5]
r=calc(a)
if(r%value/=8.0) stop 1
print *, 'record result ok'
end program
