! Invalid source.
program reject_unsupported_kind
implicit none
complex(kind=3) :: z
z = (1.0,2.0)
print *, z
end program
