module statistic_api
    implicit none
contains
    integer function first_smallest(data)
        real, intent(in) :: data(:)
        integer :: where_value(1)
        where_value = minloc(data(:))
        first_smallest = where_value(1)
    end function
end module

program witness
    implicit none
    integer :: answer
    call relay(answer)
    print '(i2)', answer
end program

subroutine relay(answer)
    use statistic_api, only: first_smallest
    implicit none
    integer, intent(out) :: answer
    real :: data(4)
    data = [2.0, -5.0, -5.0, 10.0]
    call worker()
contains
    subroutine worker()
        answer = first_smallest(data(:))
    end subroutine
end subroutine
