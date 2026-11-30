subroutine window(length, data, order, lower, upper, first, last)
    implicit none
    integer :: length
    real(8) :: data(length)
    integer :: order(length)
    real(8) :: lower, upper
    integer :: first,last
    integer :: i
    first = length+1
    last = length
    i = 1
    do
        if (i > length) exit
        if (data(order(i)) >= lower .and. data(order(i)) <= upper) then
            if (first > length) first = i
            last = i
        end if
        i = i+1
    end do
end

program verify
    implicit none
    real(8) :: data(5)
    integer :: order(5),first,last
    data = [8d0,1d0,12d0,5d0,42d0]
    order = [2,4,1,3,99]
    call window(4,data,order,4d0,10d0,first,last)
    write (*,'(2i6)') first,last
    call window(4,data,order,13d0,20d0,first,last)
    write (*,'(2i6)') first,last
    call window(0,data,order,4d0,10d0,first,last)
    write (*,'(2i6)') first,last
    write (*,'(5i6)') order
    write (*,'(5f6.1)') data
end program
