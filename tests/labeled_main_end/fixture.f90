program read_to_end
    implicit none
    integer :: n
    do
        read (*,*,end=123) n
        print '(i4)', n
    end do
123 end program read_to_end
