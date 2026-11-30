program check_maximum
    implicit none
    real(8), external :: amplitude
    real(8) :: data(-1:3),empty(0)
    data=[3d0,-7d0,4d0,5d0,99d0]
    print *,int(amplitude(4,data))
    print *,amplitude(0,empty)<0d0
end program
function amplitude(n,a)
    implicit none
    integer :: n
    real(8) :: a(n),amplitude
    amplitude=maxval(abs(a(1:n)))
end function
