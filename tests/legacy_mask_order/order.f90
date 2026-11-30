program t
    implicit none
    real(8) :: x(7)
    integer :: keep(5), order(5)
    x=[1d0,-2d0,8d0,2d0,-9d0,4d0,-99d0]
    keep=[2,6,1,4,-88]
    order=-77
    call masked_sort(6,x,0,keep,order)
    if(any(order/=-77)) stop 1
    call masked_sort(6,x,1,keep,order)
    if(order(1)/=1.or.any(order(2:)/=-77)) stop 2
    call masked_sort(6,x,4,keep,order)
    if(any(keep/=[2,6,1,4,-88])) stop 3
    print *,x,keep,order
end program

subroutine masked_sort(n,vals,m,keep,order)
    implicit none
    integer :: n,m
    real(8) :: vals(n)
    integer :: keep(m),order(m)
    integer :: i,j,k
    real(8) :: val
    call number(m,order)
    do i=2,m
        j=i
        k=order(i)
        val=vals(keep(k))
        do while(j>1)
            if(vals(keep(order(j-1)))<=val) exit
            order(j)=order(j-1)
            j=j-1
        end do
        order(j)=k
    end do
end subroutine

subroutine number(n,order)
    implicit none
    integer :: n
    integer :: order(n)
    integer :: i
    do i=1,n
        order(i)=i
    end do
end subroutine
