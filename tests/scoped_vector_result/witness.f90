module fixture_interfaces
    implicit none
    interface
        subroutine probe(x,v,jac)
            implicit none
            real, intent(inout) :: x(:)
            real, intent(in) :: v(:)
            real, intent(out) :: jac(:,:)
        end subroutine
    end interface
end module

subroutine probe(x,v,jac)
    implicit none
    real, intent(inout) :: x(:)
    real, intent(in) :: v(:)
    real, intent(out) :: jac(:,:)
    interface
        function residual(x)
            implicit none
            real, intent(in) :: x(:)
            real :: residual(size(x))
        end function
    end interface
    real :: old
    old=x(1)
    x(1)=old+0.25
    jac(:,1)=(residual(x)-v)/0.25
    x(1)=old
    old=x(2)
    x(2)=old+0.25
    jac(:,2)=(residual(x)-v)/0.25
    x(2)=old
end subroutine

program witness
    use fixture_interfaces, only: probe
    implicit none
    real :: x(2), y(2), jac(2,2)
    x=[2.0,3.0]
    y=[7.0,7.0]
    call probe(x,y,jac)
    print '(6f8.2)',jac,x
end program

function residual(x)
    implicit none
    real, intent(in) :: x(:)
    real :: residual(size(x))
    residual(1)=x(1)**2+x(2)
    residual(2)=x(2)**2-x(1)
end function
