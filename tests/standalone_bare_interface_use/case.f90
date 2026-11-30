module erf_api
    implicit none
    interface erf
        function shifted_values(x)
            real, intent(in) :: x(:)
            real :: shifted_values(size(x))
        end function
    end interface
end module
module wrapper_api
    implicit none
    interface
        function wrapper(x)
            real, intent(in) :: x(:)
            real :: wrapper(size(x))
        end function
    end interface
end module
program witness
    use wrapper_api, only: wrapper
    implicit none
    real :: x(3), y(3)
    x=[-0.5,0.0,0.5]
    y=wrapper(x)
    print '(3f12.8)', y
end program
function wrapper(x)
    use erf_api
    implicit none
    real, intent(in) :: x(:)
    real :: wrapper(size(x))
    wrapper=0.5*(1.0+erf(x))
end function
