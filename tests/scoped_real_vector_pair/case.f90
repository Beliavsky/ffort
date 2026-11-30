module kernels
    implicit none
    interface
        subroutine interpolate(n, a, x, y, work)
            integer, intent(in) :: n
            real, intent(in) :: a
            real, intent(in) :: x(:)
            real, intent(out) :: y(:)
        real, intent(out) :: work(:)
        end subroutine
        subroutine apply(x, y)
            real, intent(in) :: x(:)
            real, intent(out) :: y(:)
        end subroutine
    end interface
end module

subroutine interpolate(n, a, x, y, work)
    implicit none
    integer, intent(in) :: n
    real, intent(in) :: a
    real, intent(in) :: x(:)
    real, intent(out) :: y(:)
    real, intent(out) :: work(:)
    work=x+a
    y=n*work
end subroutine

subroutine apply(x, y)
    use kernels, only: interpolate
    implicit none
    real, intent(in) :: x(:)
    real, intent(out) :: y(:)
    real :: work(size(y))
    call interpolate(2, 0.5, x, y, work)
    print '(3f8.3)', work
end subroutine

program witness
    use kernels, only: apply
    implicit none
    real :: a(3), b(3)
    a=[1.0,2.0,-3.0]
    call apply(a,b)
    if (any(a/=[1.0,2.0,-3.0]).or.any(b/=[3.0,5.0,-5.0])) error stop 1
    print '(3f8.3)', b
end program
