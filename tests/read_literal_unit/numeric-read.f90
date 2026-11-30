program skip_headers
    implicit none
    integer :: status, i, value
    character(12) :: heading
    character(2) :: state(2)
    real :: a(2,3), y(2)
    open(8, file='fixture.dat', action='read', status='old')
    do i=1,4
        read (8, *)
    end do
    read (unit=8, fmt='(a)') heading
    read (8,*,iostat=status) value
    if (status/=0) stop 2
    print '(a,1x,i0)', trim(heading), value
    i=1
    read (8,*,iostat=status) state(i), a(i,1:3), y(i)
    if (status/=0) stop 3
    print '(a,4(1x,f3.0))', state(i), a(i,:), y(i)
    read (8,*,iostat=status)
    print '(l1)', status<0
    close(8)
end program
