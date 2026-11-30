module model_api
    implicit none
    interface
        function score(val, slope, err)
            real, intent(out) :: err
            real :: score
            interface
                function val(t)
                    real, intent(in) :: t
                    real :: val
                end function
                function slope(t)
                    real, intent(in) :: t
                    real :: slope
                end function
            end interface
        end function
    end interface
end module
function score(obj, grad, err)
    implicit none
    real, intent(out) :: err
    real :: score
    interface
        function obj(t)
            real, intent(in) :: t
            real :: obj
        end function
        function grad(t)
            real, intent(in) :: t
            real :: grad
        end function
    end interface
    score = obj(2.)
    err = grad(4.)
end function
program measure
    use model_api, only: score
    implicit none
    interface
        function first(t)
            real, intent(in) :: t
            real :: first
        end function
        function first_derivative(t)
            real, intent(in) :: t
            real :: first_derivative
        end function
        function second(t)
            real, intent(in) :: t
            real :: second
        end function
        function second_derivative(t)
            real, intent(in) :: t
            real :: second_derivative
        end function
    end interface
    real :: out, r
    integer :: i
    do i=1,2
        r = score(err=out, slope=first_derivative, val=first)
        print '(2f7.2)', r, out
        r = score(slope=second_derivative, val=second, err=out)
        print '(2f7.2)', r, out
    end do
end program
function first(t)
    implicit none
    real, intent(in) :: t
    real :: first
    first = t*t+1.
end function
function first_derivative(t)
    implicit none
    real, intent(in) :: t
    real :: first_derivative
    first_derivative = 2.*t
end function
function second(t)
    implicit none
    real, intent(in) :: t
    real :: second
    second = (t-1.)**2+3.
end function
function second_derivative(t)
    implicit none
    real, intent(in) :: t
    real :: second_derivative
    second_derivative = 2.*t-2.
end function
