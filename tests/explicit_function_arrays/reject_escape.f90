module m_escape
implicit none
contains
  integer function bad(a)
    integer :: a(1)
    call modify(a)
    bad=a(1)
  end function bad
  subroutine modify(a)
    integer, intent(inout) :: a(1)
    a(1)=8
  end subroutine modify
end module m_escape
program check_reject
use m_escape
implicit none
integer :: a(1)
a=3
if (bad(a)/=8) stop 1
end program check_reject
