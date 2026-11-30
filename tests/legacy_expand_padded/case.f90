program check_padded
    implicit none
    real(8) :: x(3),output(9)
    x=[2d0,5d0,11d0]
    output=-99d0
    call pad_spacing(3,x,2,1,1,output)
    print *,int(2d0*output)
end program
subroutine pad_spacing(n,x,before,fat,after,y)
    implicit none
    integer :: n,before,fat,after,i,j,k
    real(8) :: x(n),y(before+(n-1)*(fat+1)+1+after)
    real(8) :: delta
    delta=(x(2)-x(1))/(fat+1)
    do i=1,before
        y(i)=x(1)-delta*(before+1-i)
    end do
    k=before
    do i=1,n-1
        do j=0,fat
            k=k+1
            y(k)=x(i)+(x(i+1)-x(i))*j/(fat+1)
        end do
    end do
    y(k+1)=x(n)
    delta=(x(n)-x(n-1))/(fat+1)
    do i=1,after
        y(k+1+i)=x(n)+i*delta
    end do
end subroutine
