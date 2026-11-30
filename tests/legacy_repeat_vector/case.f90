program repeat_check
    implicit none
    real(8) :: x(3),y(7)
    x=[1d0,5d0,8d0]
    y(7)=-99d0
    call replicate(3,x,2,y)
    print *,int(y)
    call replicate(3,x,0,y)
    print *,int(y)
end program

subroutine replicate(n,x,m,y)
    implicit none
    integer :: n,m,i
    real(8) :: x(n),y(m*n)
    do i=1,n
        y(m*(i-1)+1:m*i)=x(i)
    end do
end subroutine
