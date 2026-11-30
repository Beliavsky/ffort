program witness
    implicit none
    interface
        function residual(x)
            implicit none
            real, intent(in) :: x(:)
            real :: residual(size(x))
        end function
    end interface
    real :: x(2), y(2)
    x=[2.0,3.0]
    y=residual(x)
    print '(2f8.2)', y
end program

function residual(x)
    implicit none
    real, intent(in) :: x(:)
    real :: residual(size(x))
    residual(1)=x(1)**2+x(2)
    residual(2)=x(2)**2-x(1)
end function
