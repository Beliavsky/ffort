program read_old
    implicit none
    integer, parameter :: input_unit = 21
    integer :: ios, x
    open(input_unit, file='payload.dat', status='OLD', iostat=ios)
    if (ios /= 0) stop 1
    read(input_unit, *) x
    close(input_unit)
    print '(i0)', x
end program
