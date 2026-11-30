module accumulator
    implicit none
    integer :: total = 0
end module

module helpers
    implicit none
    interface take
        subroutine take_real(value)
            real, intent(out) :: value
        end subroutine
    end interface
    interface
        function next_value(x)
            real :: next_value
            real, intent(in) :: x
        end function
    end interface
end module

program witness
    use accumulator, only: total
    use helpers, only: next_value
    implicit none
    integer :: k, rounded
    real :: x, exact
    x = 10.0
    do k = 1, 3
        rounded = int(next_value(x)) + 1
        print '(2i6)', rounded, total
    end do
    exact = next_value(x)
    print '(f6.1,i6)', exact, total
end program

real function next_value(x)
    use helpers, only: take
    implicit none
    real, intent(in) :: x
    real :: local
    call take(local)
    next_value = x + local
end function

subroutine take_real(value)
    use accumulator, only: total
    implicit none
    real, intent(out) :: value
    total = total + 1
    value = real(total)
end subroutine
