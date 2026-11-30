! Runtime safety target; GNU execution is not an oracle.
program runtime_undefined_component
implicit none
complex :: z
z%re = 3.0
print *, abs(z)
end program
