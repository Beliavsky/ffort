program fixed_input
    implicit none
    integer :: i,j,k
    character(12) :: summary
    open(8,file='example.dat',status='old')
    read(8,'(i2,i3,i5,a)') i,j,k,summary
    print '(i0,1x,i0,1x,i0,1x,a)', i,j,k,summary
    close(8)
end program
