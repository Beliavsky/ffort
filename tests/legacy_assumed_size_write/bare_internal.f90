program p
implicit none
print *,score(1)
contains
integer function score(x)
integer, intent(in) :: x
score=0
if (x>0) then
score=x+2
end if
end
end program
