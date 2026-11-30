module objective
    implicit none
contains
    real function energy(x)
        real, intent(in) :: x(:)
        interface
            function residual(x)
                implicit none
                real, intent(in) :: x(:)
                real :: residual(size(x))
            end function
        end interface
        energy=sum(residual(x)**2)
    end function
end module

program witness
    use objective
    implicit none
    real :: x(2), ans
    x=[2.0,3.0]
    ans=energy(x)
    print '(f8.2)', ans
end program

function residual(x)
    implicit none
    real, intent(in) :: x(:)
    real :: residual(size(x))
    residual(1)=x(1)**2+x(2)
    residual(2)=x(2)**2-x(1)
end function
