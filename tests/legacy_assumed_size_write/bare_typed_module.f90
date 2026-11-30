module m
implicit none
contains
integer function score(x)
integer, intent(in) :: x
score=0
if(x>0)then
score=x+2
end if
end
end module
program p
use m
implicit none
print *,score(1)
end program
