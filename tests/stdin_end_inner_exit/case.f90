program witness
    implicit none
    real :: value
    integer :: bound, i
    do
        read (*,*,end=999) value, bound
        do i=1,10
            if (i==bound) exit
            value=value+1
        end do
        write (*,'(f6.1)') value
    end do
999 write (*,*) 'done'
end program
