program check_short
implicit none
integer :: x(1)
x=3
if (total(2,x)/=0) stop 1
contains
  integer function total(n,a)
    integer, intent(in) :: n
    integer :: a(n)
    total=sum(a)
  end function total
end program check_short
