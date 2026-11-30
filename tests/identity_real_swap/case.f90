module exchanges
    implicit none
    interface exchange
        module procedure move_scalar, move_vector
    end interface
contains
    subroutine move_scalar(a,b)
        real, intent(inout) :: a,b
        real :: temp
        temp=a
        a=b
        b=temp
    end subroutine
    subroutine move_vector(a,b)
        real, intent(inout) :: a(:),b(:)
        real :: temp(size(a))
        temp=a
        a=b
        b=temp
    end subroutine
end module

program witness
    use exchanges, only: exchange
    implicit none
    real :: y(3), p(2,2)
    integer :: i
    i=1
    y=[2.0,4.0,6.0]
    p=reshape([1.0,2.0,3.0,4.0],[2,2])
    call exchange(y(i), y(1))
    call exchange(p(i,:), p(1,:))
    call exchange(y(1), y(2))
    print '(7f6.1)', y,p
end program
