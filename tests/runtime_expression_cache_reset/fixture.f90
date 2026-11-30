program cache_reset
    implicit none
    integer :: i, a(4)
    a = [1,2,3,4]
    do i = 1, 4
        print '(i2,1x,a)', i, repeat('t',i)
        print *, pack(a, a > i)
        a = a - [0,0,0,1]
    end do
    print '(a)', 'done'
end program
