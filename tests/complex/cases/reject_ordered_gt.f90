! Invalid Fortran: complex numbers have no ordered comparison.
program reject_ordered_gt
implicit none
complex :: a, b
a = (1.0,2.0)
b = (2.0,3.0)
print *, a > b
end program
