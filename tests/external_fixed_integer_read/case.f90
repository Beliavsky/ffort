program calendar_fields
    use, intrinsic :: iso_fortran_env, only : int64
    implicit none
    integer :: month, day, ios
    integer(int64) :: year
    open(7,file='example.dat',status='old')
    read(7, '(i2, I3, i12)', iostat=ios) month, day, year
    if (ios /= 0) stop 1
    print '(i0,1x,i0,1x,i0)', month, day, year
    read(7, '(I2,i3,i12)', iostat=ios) month, day, year
    if (ios > 0) print '(a)', 'bad field'
    if (ios <= 0) stop 2
    read(7, '(i2,i3,i12)', iostat=ios) month, day, year
    if (ios /= 0) stop 3
    print '(i0,1x,i0,1x,i0)', month, day, year
    read(7, '(i2,i3,i12)', iostat=ios) month, day, year
    if (ios >= 0) stop 4
    print '(a)', 'end of file'
    close(7)
end program
