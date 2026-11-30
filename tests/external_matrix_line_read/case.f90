program matrix_line
    implicit none
    integer :: matrix(3,4), i, j, row, col, n, m, stat, marker
    matrix = -1
    open(17,file='test.dat',status='old')
    read(17,*) row, col, n, m
    do i=1,row
        read(17,*,iostat=stat) (matrix(i,j),j=1,n)
    end do
    if (stat /= 0) error stop 1
    if (j /= n+1) error stop 2
    read(17,*,iostat=stat) (matrix(i,col),i=1,m)
    if (stat /= 0) error stop 3
    if (i /= m+1) error stop 4
    read(17,*) marker
    if (marker /= 77) error stop 5
    print '(12i5)', matrix
end program
