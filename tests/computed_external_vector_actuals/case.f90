module interfaces
    implicit none
    interface copy_twice
        function vector(x)
            real(8), intent(in) :: x(:)
            real(8) :: vector(size(x))
        end function
    end interface
end module
program witness
    use interfaces, only: copy_twice
    implicit none
    real(8) :: a(4),b(4),z(4),empty(0)
    logical :: take_a(4)
    a=[2.0_8,4.0_8,6.0_8,8.0_8]
    b=[1.0_8,2.0_8,3.0_8,4.0_8]
    take_a=a>5.0_8
    z=copy_twice(a+b)
    if (any(z/=[6.0_8,12.0_8,18.0_8,24.0_8])) error stop 1
    z=copy_twice(a/sqrt(4.0_8))
    if (any(z/=a)) error stop 6
    z=copy_twice(sqrt(a*a))
    if (any(z/=2.0_8*a)) error stop 7
    z=copy_twice(merge(a,b,take_a))
    if (any(z/=[2.0_8,4.0_8,12.0_8,16.0_8])) error stop 2
    z(:2)=copy_twice(pack(a,take_a)+1.0_8)
    if (any(z(:2)/=[14.0_8,18.0_8])) error stop 3
    z(:2)=copy_twice(a(4:2:-2)-b(1:2))
    if (any(z(:2)/=[14.0_8,4.0_8])) error stop 4
    empty=copy_twice(pack(a,a<0.0_8))
    if (any(a/=[2.0_8,4.0_8,6.0_8,8.0_8])) error stop 5
    print '(2f6.1)', z(:2)
end program
function vector(x)
    implicit none
    real(8), intent(in) :: x(:)
    real(8) :: vector(size(x))
    vector=2.0_8*x
end function
