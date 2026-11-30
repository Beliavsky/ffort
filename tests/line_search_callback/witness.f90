module search_interface
    implicit none
    interface
        subroutine try_point(xold,fold,g,p,x,f,stpmax,check,func)
            implicit none
            real, intent(in) :: xold(:),fold,g(:),stpmax
            real, intent(inout) :: p(:)
            real, intent(out) :: x(:),f
            logical, intent(out) :: check
            interface
                function func(x)
                    implicit none
                    real, intent(in) :: x(:)
                    real :: func
                end function
            end interface
        end subroutine
    end interface
end module

subroutine try_point(xold,fold,g,p,x,f,stpmax,check,func)
    implicit none
    real, intent(in) :: xold(:),fold,g(:),stpmax
    real, intent(inout) :: p(:)
    real, intent(out) :: x(:),f
    logical, intent(out) :: check
    interface
        function func(x)
            implicit none
            real, intent(in) :: x(:)
            real :: func
        end function
    end interface
    x=xold+p
    f=func(x)
    check=maxval(abs(p))<epsilon(stpmax)
    if(check)x=xold
end subroutine

program witness
    use search_interface, only: try_point
    implicit none
    interface
        function value(x)
            implicit none
            real, intent(in) :: x(:)
            real :: value
        end function
    end interface
    real :: xold(2),p(2),x(2),g(2),f
    logical :: check
    xold=0.0
    g=[-1.0,0.0]
    p=[0.5,0.0]
    call try_point(xold,0.5,g,p,x,f,1.0,check,value)
    print '(l2,3es24.16)',check,x,f
    p=[2.0**(-24),0.0]
    call try_point(xold,0.5,g,p,x,f,1.0,check,value)
    print '(l2,3es24.16)',check,x,f
end program

function value(x)
    implicit none
    real, intent(in) :: x(:)
    real :: value
    value=0.5*((x(1)-1.0)**2+(x(1)+x(2))**2)
end function
