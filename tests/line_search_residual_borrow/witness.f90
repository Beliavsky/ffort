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

module workspace
    implicit none
    real, pointer :: residual_vector(:)
contains
    real function objective(x)
        real, intent(in) :: x(:)
        interface
            function residual(x)
                real, intent(in) :: x(:)
                real :: residual(size(x))
            end function
        end interface
        if (.not.associated(residual_vector)) error stop 'unassociated residual'
        residual_vector=residual(x)
        objective=0.5*dot_product(residual_vector,residual_vector)
    end function
end module

subroutine probe(n, step)
    use search_interface, only: try_point
    use workspace
    implicit none
    integer, intent(in) :: n
    real, intent(in) :: step
    real, target :: work(n)
    real :: xold(n), g(n), p(n), x(n), f
    logical :: check
    xold=0.0
    g=[-1.0,0.0]
    p=[step,0.0]
    work=-99.0
    residual_vector=>work
    call try_point(xold,0.5,g,p,x,f,1.0,check,objective)
    print '(l2,5es24.16)',check,x,f,work
end subroutine

program witness
    implicit none
    call probe(2,0.5)
    call probe(2,2.0**(-24))
end program

function residual(x)
    implicit none
    real, intent(in) :: x(:)
    real :: residual(size(x))
    residual(1)=x(1)-1.0
    residual(2)=x(1)+x(2)
end function
