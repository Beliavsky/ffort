module interfaces
    implicit none
    interface choose
        function twice_s(x)
            integer, intent(in) :: x
            integer :: twice_s
        end function
        function twice_v(x)
            integer, intent(in) :: x(:)
            integer :: twice_v(size(x))
        end function
    end interface
    interface
        function nested(n)
            integer, intent(in) :: n
            integer :: nested
        end function
    end interface
end module
program witness
    use interfaces, only: nested
    implicit none
    integer :: a
    a=nested(10)
    if (a/=28) error stop 1
    print '(i4)', a
end program
function nested(n)
    use interfaces, only: choose
    implicit none
    integer, intent(in) :: n
    integer :: nested, a(2)
    a=[n,1]
    nested=sum(choose(x=a))+choose(3)
end function
function twice_s(x)
    implicit none
    integer, intent(in) :: x
    integer :: twice_s
    twice_s=2*x
end function
function twice_v(x)
    implicit none
    integer, intent(in) :: x(:)
    integer :: twice_v(size(x))
    twice_v=2*x
end function
