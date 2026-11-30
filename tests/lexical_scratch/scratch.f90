module lexical_scratch
    implicit none
contains
    function transform(x) result(y)
        real, intent(in) :: x(:)
        real :: y(size(x))
        real, allocatable :: scratch(:), unrelated(:)
        logical, allocatable :: signmask(:)
        integer :: n
        allocate(unrelated(17))
        unrelated=0.0
        y=part(x)
        y=y+part(-x)
        if (allocated(scratch).or.allocated(signmask)) error stop 1
        if (size(unrelated)/=17) error stop 2
    contains
        function part(x) result(y)
            real, intent(in) :: x(:)
            real :: y(size(x))
            n=size(x)
            allocate(scratch(n),signmask(n))
            scratch=x
            signmask=(x<0.0)
            y=merge(-2.0*scratch,scratch,signmask)
            deallocate(scratch,signmask)
        end function
    end function
end module
program witness
    use lexical_scratch, only: transform
    implicit none
    real :: x(2), z(3)
    x=transform([-2.0,1.0])
    z=transform([0.0,-5.0,2.0])
    if (any(x/=[6.0,3.0]).or.any(z/=[0.0,15.0,6.0])) error stop 3
    print '(2f8.3)', x
    print '(3f8.3)', z
end program
