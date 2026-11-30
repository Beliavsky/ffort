module reduction_api
    implicit none
    interface evaluate
        function reduce_real(a, x)
            real, intent(in) :: a
            real, intent(in) :: x(:)
            real :: reduce_real
        end function
        function reduce_integer(a, x)
            integer(8), intent(in) :: a
            integer(8), intent(in) :: x(:)
            integer(8) :: reduce_integer
        end function
    end interface
end module
function reduce_real(a, x)
    implicit none
    real, intent(in) :: a
    real, intent(in) :: x(:)
    real :: reduce_real
    reduce_real = a+sum(x)
end function
function reduce_integer(a,x)
    implicit none
    integer(8), intent(in) :: a
    integer(8), intent(in) :: x(:)
    integer(8) :: reduce_integer
    reduce_integer = a+sum(x)
end function
program check_descriptor_function
    use reduction_api, only: evaluate
    implicit none
    real :: x(5), t
    integer(8) :: y(5), s
    x = [1.,2.,3.,4.,5.]
    y = int(x,8)
    t = evaluate(0.5, x(2:4))
    s = evaluate(3000000000_8, y(5:1:-2))
    print '(f7.1,i13)', t, s
    t = evaluate(2.0, [x(1), 2.0*x(5)])
    print '(f7.1)', t
end program
