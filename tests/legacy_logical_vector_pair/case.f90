program check_equal
    implicit none
    logical, external :: same_prefix
    real(8) :: a(4),b(4),empty(0)
    a=[1d0,2d0,3d0,4d0]
    b=[1d0,2d0,3d0,9d0]
    print *,same_prefix(3,a,b),same_prefix(4,a,b),same_prefix(0,empty,empty)
end program
function same_prefix(n,a,b)
    implicit none
    integer :: n
    real(8) :: b(n),a(n)
    logical(kind=4) :: same_prefix
    same_prefix=all(a(1:n)==b(1:n))
end function
