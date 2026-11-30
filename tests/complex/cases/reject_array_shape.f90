! Invalid source.
program reject_array_shape
implicit none
complex :: a(2), b(3)
b = (1.0,2.0)
a = b
print *, a
end program
