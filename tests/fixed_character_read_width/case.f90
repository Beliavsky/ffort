program width_input
    implicit none
    character(3) :: x, v(1)
    open(17,file='test.dat',status='old')
    read(17,'(a2)') x
    print '(a,a,a)', '<',x,'>'
    read(17,'(a5)') v(1)
    print '(a,a,a)', '<',v(1),'>'
    read(17,'(a5)') x
    print '(a,a,a)', '<',x,'>'
    read(*,'(a4)') x
    print '(a,a,a)', '<',x,'>'
end program
