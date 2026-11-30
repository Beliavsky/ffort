module kinds
    integer, parameter :: ck=kind((1.0,1.0))
end module
subroutine outer(a)
    use kinds
    implicit none
    real, intent(out) :: a
    complex(ck) :: del
    del=cmplx(2.0,3.0)
    a=absc(del-1.0)
contains
    function absc(z)
        complex(ck), intent(in) :: z
        real :: absc
        absc=abs(real(z))+abs(aimag(z))
    end function
end subroutine
program main
    real :: a
    call outer(a)
    print '(f4.1)', a
end program
