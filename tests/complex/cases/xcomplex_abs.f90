! Taken from the ofort test suite.
implicit none
complex :: z(2)
z%re = 3.0
z%im = 4.0
print*,z
print*,abs(z)
end
