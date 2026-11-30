program table_input
    implicit none
    integer :: i,j,mat(2,3),status,next
    character(2) :: heading(3)
    character(5) :: labels(2)
    mat=-99
    open(16,file='test.dat',status='old')
    read(16,'(2x,3a4/)',iostat=status) (heading(j),j=1,3)
    if (status/=0 .or. j/=4) error stop 1
    do i=1,2
        read(16,'(a3,3i4)',iostat=status) labels(i),(mat(i,j),j=1,3)
        if (status/=0 .or. j/=4) error stop 2
    end do
    read(16,*) next
    print '(3a3,2a6,7i5)', heading,labels,mat,next
end program
