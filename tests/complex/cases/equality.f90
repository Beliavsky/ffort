! Focused complex-number acceptance test.
program equality
implicit none
complex :: a(3), b(3)
a = [(1.0,2.0),(3.0,4.0),(0.0,0.0)]
b = a
if (.not. all(a==b)) error stop 1
if (any(a/=b)) error stop 2
b(1) = (1.0,-2.0)
b(2) = (-3.0,4.0)
if (.not. all(a/=b .eqv. [.true.,.true.,.false.])) error stop 3
if (.not. all(a==(0.0,0.0) .eqv. [.false.,.false.,.true.])) error stop 4
if ((0.0,-0.0) /= (-0.0,0.0)) error stop 5
print *, 'PASS'
end program equality
