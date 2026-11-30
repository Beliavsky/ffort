module interfaces
    implicit none
    interface update
        function compute(x)
            integer, intent(in) :: x(:)
            integer :: compute(size(x))
        end function
    end interface
end module
program witness
    use interfaces, only: update
    implicit none
    integer :: a(2), b(2), z(2)
    a=[10,20]
    z=update(a)
    if (any(z/=[11,22])) error stop 1
    b=[30,40]
    z=update(b)
    if (any(z/=[32,44])) error stop 2
    z=update(b+1)
    if (any(z/=[34,47])) error stop 3
    print '(2i4)',z
end program
function compute(x)
    implicit none
    integer, intent(in) :: x(:)
    integer :: compute(size(x))
    integer, save :: counter=0
    integer, save :: memo(2)
    real, save :: data(4)
    real :: local(3)
    local=[2.0,5.0,8.0]
    if (counter==0) then
        memo(1)=0
        memo(2)=0
        data(1)=1.0
        data(2:4)=local
    end if
    counter=counter+1
    memo(1)=memo(1)+int(data(1))
    memo(2)=memo(2)+int(data(2))
    compute=x+memo
end function
