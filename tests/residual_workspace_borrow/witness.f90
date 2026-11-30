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
        objective=0.5*sum(residual_vector**2)
    end function
end module

subroutine probe(n,val)
    use workspace
    implicit none
    integer, intent(in) :: n
    real, intent(in) :: val
    real, target :: work(n)
    real :: x(n), f
    x=[val,0.0]
    work=-99.0
    residual_vector=>work
    f=objective(x)
    print '(3es24.16)', f, work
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
