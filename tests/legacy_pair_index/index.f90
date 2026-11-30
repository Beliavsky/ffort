program test_pair_order
    implicit none
    real(8) :: x(7),y(7)
    integer :: order(7),i
    x=[2d0,1d0,2d0,-1d0,3d0,1d0,99d0]
    y=[2d0,7d0,2d0,4d0,0d0,-1d0,199d0]
    order=-100
    call pair_order(0,x,y,order)
    if(any(order/= -100)) stop 1
    call pair_order(1,x,y,order)
    if(order(1)/=1.or.any(order(2:7)/= -100)) stop 2
    call pair_order(6,x,y,order)
    if(any(order/=[4,6,2,1,3,5,-100])) stop 3
    print *,order
    do i=1,6
        print *,x(order(i)),y(order(i))
    end do
    if(any(x/=[2d0,1d0,2d0,-1d0,3d0,1d0,99d0])) stop 4
    if(any(y/=[2d0,7d0,2d0,4d0,0d0,-1d0,199d0])) stop 5
end program

subroutine pair_order(n,x,y,order)
    implicit none
    integer :: n
    integer :: order(n)
    integer :: i,j,tmp
    real(8) :: x(n)
    real(8) :: y(n)
    call fill_indices(n,order)
    do i=2,n
        j=i
        do while (j>1)
            if(x(order(j))<x(order(j-1)).or. &
                (x(order(j))==x(order(j-1)).and.y(order(j))<y(order(j-1)))) then
                tmp=order(j)
                order(j)=order(j-1)
                order(j-1)=tmp
                j=j-1
            else
                exit
            end if
        end do
    end do
end subroutine

subroutine fill_indices(n,order)
    implicit none
    integer :: n
    integer :: order(n)
    integer :: i
    do i=1,n
        order(i)=i
    end do
end subroutine
