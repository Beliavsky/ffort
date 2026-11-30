module scales
    implicit none
    private
    public :: stretch
    interface stretch
        module procedure stretched_integers, stretched_reals
    end interface
contains
    function stretched_integers(a) result(out)
        integer, intent(in) :: a(:)
        integer :: out(size(a))
        out=2*a
    end function
    function stretched_reals(a) result(out)
        real, intent(in) :: a(:)
        real :: out(size(a))
        out=3.0*a
    end function
end module

integer function total()
    use scales, only: stretch
    implicit none
    integer :: a(3)
    a=[1,2,3]
    total=sum(stretch(a))
end function

program demo
    implicit none
    integer, external :: total
    integer :: result
    result=total()
    print '(i0)', result
end program
