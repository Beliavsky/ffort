program stdin_end
    implicit none
    integer :: a, b, i, result, count, st
    count = 0
    do
        read(*, *, end=200, iostat=st) a, b
        if (st /= 0) error stop 2
        result = 0
        do i = a, b
            if (mod(i, 2) == 0) then
                result = result + i
            else
                result = result - i
            end if
        end do
        count = count + 1
        print '(i4)', result
    end do
200 write(*, *) 'DONE'
    if (st >= 0) error stop 3
    print '(i4)', count
end program
