! Focused complex-number acceptance test.
program mixed_arithmetic
implicit none
complex :: z, w
z = (1.0,2.0)
if (z+2 /= (3.0,2.0) .or. 2+z /= (3.0,2.0)) error stop 1
if (z-2 /= (-1.0,2.0) .or. 2-z /= (1.0,-2.0)) error stop 2
if (z*2 /= (2.0,4.0) .or. 2*z /= (2.0,4.0)) error stop 3
if (z/2 /= (0.5,1.0)) error stop 4
if (abs(2/z-(0.4,-0.8)) > 1.e-6) error stop 5
if (z+0.5 /= (1.5,2.0) .or. 0.5+z /= (1.5,2.0)) error stop 6
if (z-0.5 /= (0.5,2.0) .or. 0.5-z /= (-0.5,-2.0)) error stop 7
if (z*0.5 /= (0.5,1.0) .or. 0.5*z /= (0.5,1.0)) error stop 8
if (z/0.5 /= (2.0,4.0)) error stop 9
if (abs(0.5/z-(0.1,-0.2)) > 1.e-6) error stop 10
w = -(z+(3.0,-1.0))*2
if (w /= (-8.0,-2.0)) error stop 11
print *, 'PASS'
end program mixed_arithmetic
