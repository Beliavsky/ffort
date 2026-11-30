module bare_mod
implicit none
contains
subroutine bump(x)
integer, intent(inout) :: x
if (x>0) then
x=x+2
end if
end subroutine wrong_name
end module
program p
use bare_mod
implicit none
integer :: x
x=1
call bump(x)
print *,x
end program
