program demo
    implicit none
    external :: objective
    real(kind=8) :: value
    call sample(objective,value)
    if (abs(value-360.0d0) > 1.0d-10) error stop 1
    print *, value
end program demo

subroutine sample(fx,value)
    implicit none
    external fx
    real(kind=8), intent(out) :: value
    real(kind=8) :: x(-2:1), first, second
    x(-2) = 1.0d0
    x(-1) = 2.0d0
    call fx(2,x,first)
    x(-2) = 2.0d0
    call fx(2,x,second)
    value = 100.0d0*first + 15.0d0*second
end subroutine sample

subroutine objective(n,x,f)
    implicit none
    integer, intent(in) :: n
    real(kind=8), intent(in) :: x(n)
    real(kind=8), intent(out) :: f
    x(1) = 0.0d0
    f = x(1) + x(2) - 0.0d0
end subroutine objective
