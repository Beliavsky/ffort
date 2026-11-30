! Focused complex-number acceptance test.
program procedure_arrays
implicit none
complex :: a(4), b(2)
a = [(1.0,1.0),(2.0,2.0),(3.0,3.0),(4.0,4.0)]
call transform(a(1:4:2),b)
if (any(a /= [(1.0,-1.0),(2.0,2.0),(3.0,-3.0),(4.0,4.0)])) error stop 1
if (any(b /= [(2.0,-2.0),(6.0,-6.0)])) error stop 2
call set_element(a(2), (8.0,-8.0))
if (a(2) /= (8.0,-8.0)) error stop 3
print *, 'PASS'
contains
subroutine transform(x,y)
complex, intent(inout) :: x(:)
complex, intent(out) :: y(:)
x = conjg(x)
y = 2*x
end subroutine
subroutine set_element(x,value)
complex, intent(out) :: x
complex, intent(in) :: value
x = value
end subroutine
end program procedure_arrays
