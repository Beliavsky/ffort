module api
    implicit none
    interface
        subroutine relay(x,func)
            real, dimension(:), intent(in) :: x
            interface
                function func(y)
                    real, dimension(:), intent(in) :: y
                    real, dimension(size(y)) :: func
                end function
            end interface
        end subroutine
    end interface
end module

subroutine relay(x,func)
    implicit none
    real, dimension(:), intent(in) :: x
    interface
        function func(y)
            real, dimension(:), intent(in) :: y
            real, dimension(size(y)) :: func
        end function
    end interface
    print '(f8.2)', sum(x)
end subroutine

function transform(x)
    implicit none
    real, dimension(:), intent(in) :: x
    real, dimension(size(x)) :: transform
    transform = x + sum(x)
end function

program witness
    use api, only: relay
    implicit none
    interface
        function transform(x)
            real, dimension(:), intent(in) :: x
            real, dimension(size(x)) :: transform
        end function
    end interface
    real :: input(3)
    input = [1.,-2.,3.]
    call relay(input,transform)
    print '(3f7.2)', input
end program
