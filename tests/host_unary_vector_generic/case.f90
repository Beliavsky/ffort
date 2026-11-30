module operators
    implicit none
    interface rescale
        function scale_scalar(x)
            real, intent(in) :: x
            real :: scale_scalar
        end function
        function scale_vector(x)
            real, intent(in) :: x(:)
            real :: scale_vector(size(x))
        end function
    end interface
    interface
        function outer(x)
            real, intent(in) :: x(:)
            real :: outer(size(x))
        end function
    end interface
end module
function scale_scalar(x)
    implicit none
    real, intent(in) :: x
    real :: scale_scalar
    scale_scalar=9.0*x
end function
function scale_vector(x)
    implicit none
    real, intent(in) :: x(:)
    real :: scale_vector(size(x))
    scale_vector=3.0*x
end function
function outer(x)
    use operators, only: rescale
    implicit none
    real, intent(in) :: x(:)
    real :: outer(size(x))
    real, allocatable :: scratch(:)
    outer=inner(x)
contains
    function inner(input) result(out)
        real, intent(in) :: input(:)
        real :: out(size(input))
        allocate(scratch(1))
        scratch=input
        out=rescale(scratch)
        deallocate(scratch)
    end function
end function
program witness
    use operators, only: outer
    implicit none
    real :: x(2), z(3)
    x=outer([-1.0,2.0])
    z=outer([0.0,4.0,-3.0])
    if (any(x/=[-3.0,6.0]).or.any(z/=[0.0,12.0,-9.0])) error stop 1
    print '(2f8.3)', x
    print '(3f8.3)', z
end program
