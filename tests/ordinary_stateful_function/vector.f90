module vector_helpers
    implicit none
    interface fill
        subroutine fill_vector(value)
            real, intent(out) :: value(:)
        end subroutine
    end interface
    interface
        function calculate(n)
            integer, intent(in) :: n
            real :: calculate
        end function
    end interface
end module

module counts
    implicit none
    integer :: steps = 0
end module

program witness
    use counts, only: steps
    use vector_helpers, only: calculate
    implicit none
    integer :: n
    real :: result
    n = 3
    result = calculate(n)
    print '(f6.1,i5)',result,steps
    result = calculate(2)
    print '(f6.1,i5)',result,steps
end program

function calculate(n)
    use vector_helpers, only: fill
    implicit none
    integer, intent(in) :: n
    real :: x(5), y(2)
    real :: calculate
    x = -1.0
    call fill(x(2:n+1))
    call fill(y)
    calculate = sum(x) + sum(y)
end function

subroutine fill_vector(value)
    use counts, only: steps
    implicit none
    real, intent(out) :: value(:)
    integer :: k
    do k=1,size(value)
        steps = steps + 1
        value(k) = real(steps)
    end do
end subroutine
