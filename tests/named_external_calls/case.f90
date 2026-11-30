module interfaces
    implicit none
    interface transform
        subroutine transform_i(x, y)
            integer, intent(in) :: x
            integer, intent(out) :: y
        end subroutine
        subroutine transform_r(x, y)
            real, intent(in) :: x
            real, intent(out) :: y
        end subroutine
        subroutine transform_v(x, y)
            real, dimension(:), intent(in) :: x
            real, dimension(:), intent(out) :: y
        end subroutine
    end interface
end module

program example
    use interfaces, only: transform
    implicit none
    integer :: a
    real :: b, work(3), input(3)
    call transform(2, a)
    call transform(y=b, x=4.0)
    input = [1.0, 2.0, 3.0]
    call transform(input, work)
    call use_local(a)
    print '(i2,1x,f4.1,3(1x,f4.1))', a, b, work
end program

subroutine transform_i(x, y)
    implicit none
    integer, intent(in) :: x
    integer, intent(out) :: y
    y = x + 10
end subroutine

subroutine transform_r(x, y)
    implicit none
    real, intent(in) :: x
    real, intent(out) :: y
    y = 2.0 * x
end subroutine

subroutine transform_v(x, y)
    implicit none
    real, intent(in) :: x(:)
    real, intent(out) :: y(:)
    y = x + 5.0
end subroutine

subroutine use_local(a)
    use interfaces, only: transform
    implicit none
    integer, intent(inout) :: a
    integer :: t
    t = a
    call transform(t, a)
end subroutine
