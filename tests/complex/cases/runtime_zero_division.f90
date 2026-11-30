! Runtime safety target; GNU execution is not an oracle.
program runtime_zero_division
implicit none
complex :: z, zero
z = (1.0,2.0)
zero = (0.0,0.0)
print *, z/zero
end program
