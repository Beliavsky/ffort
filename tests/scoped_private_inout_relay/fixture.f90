module api
    implicit none
    interface
        subroutine pair(left, right)
            real, intent(inout), dimension(:) :: left, right
        end subroutine
    end interface
end module

program driver
    implicit none
    call probe(3)
end program

subroutine probe(n)
    use api, only: pair
    implicit none
    integer, intent(in) :: n
    real :: x(n), y(n)
    integer :: i
    do i=1,n
        x(i)=real(i)
        y(i)=real(i+4)
    end do
    call pair(x,y)
    print '(6f8.2)',x,y
end subroutine

subroutine pair(left,right)
    implicit none
    real, intent(inout), dimension(:) :: left, right
    left=3.0*left
    right=right+left
end subroutine
