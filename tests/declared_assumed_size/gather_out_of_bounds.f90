program test_bounds
    implicit none
    real(8) :: a(2)
    a=[1d0,2d0]
    call report(3,a)
end program
subroutine report(n,a)
    implicit none
    integer :: n
    real(8) :: a(*)
    print *,sum(a([1,n]))
end subroutine
