module interfaces
    implicit none
    interface dispatch
        function combine(x,s,y)
            integer, intent(in) :: x(:)
            integer, intent(in) :: s
            integer, intent(in) :: y(:)
            integer :: combine(size(y))
        end function
    end interface
end module
program witness
    implicit none
    integer :: z(3), first, second, third
    call relay(first,second,third)
    z=[first,second,third]
    if (any(z/=[12,23,34])) error stop 1
    print '(3i4)', z
end program
subroutine relay(first,second,third)
    use interfaces, only: dispatch
    implicit none
    integer, intent(out) :: first,second,third
    integer :: z(3)
    integer :: x(2), y(3)
    x=[2,3]
    y=[9,20,31]
    z=dispatch(y=y, x=x, s=1)
    first=z(1);second=z(2);third=z(3)
end subroutine
function combine(x,s,y)
    implicit none
    integer, intent(in) :: x(:)
    integer, intent(in) :: s
    integer, intent(in) :: y(:)
    integer :: combine(size(y))
    combine=y+x(1)+s
end function
