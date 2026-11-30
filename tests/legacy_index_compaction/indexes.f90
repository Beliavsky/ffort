program test
    implicit none
    real(8) :: data(6)
    integer :: order(6), n
    data=[1d0,2d0,2d0,4d0,5d0,99d0]
    order=[1,2,3,4,5,77]
    n=5
    call remove_first(n,data,order,2d0)
    if(n/=4.or.any(data/=[1d0,2d0,4d0,5d0,0d0,99d0])) stop 1
    if(any(order/=[1,2,3,4,0,77])) stop 2
    print *,n,data,order
    call remove_first(n,data,order,-1d0)
    if(n/=4.or.any(order/=[1,2,3,4,0,77])) stop 3
    call remove_first(n,data,order,2d0)
    if(n/=3.or.any(data/=[1d0,4d0,5d0,0d0,0d0,99d0])) stop 4
    print *,n,data,order
end program

subroutine remove_first(n,data,order,value)
    implicit none
    integer :: n
    real(8) :: data(*)
    integer :: order(*)
    real(8) :: value
    integer :: left,hit,right,i,j
    call find_position(n,data,order,value,left,hit,right)
    if(hit==0) return
    j=order(hit)
    data(j:n-1)=data(j+1:n)
    data(n)=0d0
    do i=hit,n-1
        order(i)=order(i+1)
    end do
    do i=1,n-1
        if(order(i)>j) order(i)=order(i)-1
    end do
    order(n)=0
    n=n-1
end

subroutine find_position(n,data,order,value,left,hit,right)
    implicit none
    integer :: n
    real(8) :: data(n)
    integer :: order(n)
    real(8) :: value
    integer :: left,hit,right,i
    left=0
    hit=0
    right=n+1
    i=1
    do
        if(i>n) return
        if(data(order(i))==value) then
            left=i-1
            hit=i
            right=i+1
            return
        end if
        i=i+1
    end do
end
