! Focused complex-number acceptance test.
program procedure_scalars
implicit none
complex :: z, result
z = (1.0,2.0)
call update(z,result)
if (z /= (2.0,1.0) .or. result /= (4.0,2.0)) error stop 1
if (twice(z) /= result) error stop 2
print *, 'PASS'
contains
subroutine update(x,y)
complex, intent(inout) :: x
complex, intent(out) :: y
x = x+(1.0,-1.0)
y = twice(x)
end subroutine
function twice(x) result(y)
complex, intent(in) :: x
complex :: y
y = 2*x
end function
end program procedure_scalars
