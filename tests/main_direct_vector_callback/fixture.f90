program direct_vector_use
    implicit none
    interface
        function power_vector(x)
            real, intent(in) :: x(:)
            real :: power_vector(size(x))
        end function
    end interface
    real :: vals(5), out(3)
    vals = [-9., 2., 3., 4., -9.]
    out = power_vector(vals(2:4))
    print '(3f8.2)', out
    out = power_vector([1., 2., 3.])
    print '(3f8.2)', out
end program
function power_vector(x)
    implicit none
    real, intent(in) :: x(:)
    real :: power_vector(size(x))
    power_vector = x**2 + sin(0.0*x)
end function
