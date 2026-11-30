program check_reject
implicit none
integer :: x(1)
x=3
if (bad(x)/=8) stop 1
contains
  integer function bad(a)
    integer :: a(1)
    a(1)=8
    bad=a(1)
  end function bad
end program check_reject
