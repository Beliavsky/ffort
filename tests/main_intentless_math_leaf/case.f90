program probe
    implicit none
    real, parameter :: offset=2.0
    real :: answer
    answer=transform(0.0)
    print '(f5.2)', answer
contains
    real function transform(x)
        real :: x
        transform=exp(-x)+sqrt(offset*offset)
    end function
end program
