module isolated_arrays
implicit none
contains
subroutine bump1()
integer :: a(2,2)=reshape([1,2,3,4],[2,2])
print *,a(1,2)
a(1,2)=a(1,2)+1
end subroutine
subroutine bump10()
integer :: a(2,2)=reshape([1,2,3,4],[2,2])
print *,a(1,2)
a(1,2)=a(1,2)+10
end subroutine
end module
program p
use isolated_arrays
implicit none
call bump1()
call bump10()
call bump1()
call bump10()
end program
