program saved_state
    implicit none
    real, external :: cached
    real :: a, b
    integer :: i, j
    a = cached(4)
    b = cached(0)
    call cached_cells(7, i)
    call cached_cells(0, j)
    print '(f4.1,1x,f4.1,1x,i2,1x,i2)', a, b, i, j
end program

real function cached(n)
    implicit none
    integer, intent(in) :: n
    integer, parameter :: maxn = 6, scale = 2
    real, save :: table(0:maxn*scale-1)
    if (n /= 0) table(0) = real(n)
    cached = table(0)
end function

subroutine cached_cells(n, m)
    implicit none
    integer, intent(in) :: n
    integer, intent(out) :: m
    integer, save :: memo(0:1,2:3)
    logical, save :: flags(2)
    if (n /= 0) then
        memo(1,3) = n
        flags(2) = .true.
    end if
    m = 0
    if (flags(2)) m = memo(1,3)
end subroutine
