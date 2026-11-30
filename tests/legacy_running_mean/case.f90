program check_running_mean
    implicit none
    real(8) :: x(4), y(5)
    x=[2d0,4d0,9d0,-90d0]
    y(5)=-99d0
    call running_mean(3,x,y)
    print *,int(y)
    call running_mean(0,x,y)
    print *,int(y(1:2))
    print *,int(x)
end program

subroutine running_mean(n,x,y)
    implicit none
    integer :: n,i
    real(8) :: y(n+1)
    real(8) :: x(n)
    y(1)=0d0
    do i=2,n+1
        y(i)=y(i-1)+x(i-1)
    end do
    do i=2,n+1
        y(i)=y(i)/real(i-1,kind=8)
    end do
end subroutine
