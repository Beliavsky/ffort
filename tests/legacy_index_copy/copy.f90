program test_copy
    implicit none
    integer :: order(6), out_order(6), m
    real(8) :: values(6), output(6)
    values=[4d0,3d0,4d0,1d0,3d0,8d0]
    order=[4,2,5,1,3,6]
    output=-7d0
    out_order=-9
    call unique_copy(6,values,order,m,output,out_order)
    if(m/=4.or.any(output/=[1d0,3d0,4d0,8d0,-7d0,-7d0])) stop 1
    if(any(out_order/=[1,2,3,4,-9,-9])) stop 2
    print *,m,output,out_order

    output=-5d0
    out_order=-10
    call unique_copy(0,values,order,m,output,out_order)
    if(m/=0.or.any(output/=-5d0).or.any(out_order/=-10)) stop 3
    print *,m,output,out_order
end program

subroutine unique_copy(n,x,ix,m,y,iy)
    implicit none
    integer :: n
    integer :: ix(n)
    integer :: iy(n)
    integer :: m
    integer :: i, used
    real(8) :: x(n)
    real(8) :: y(n)
    real(8) :: tmp(n)
    used=0
    i=0
    do
        i=i+1
        if(i>n) exit
        if(used/=0) then
            if(tmp(used)==x(ix(i))) cycle
        end if
        used=used+1
        tmp(used)=x(ix(i))
    end do
    m=used
    y(1:m)=tmp(1:used)
    call renumber(m,iy)
end

subroutine renumber(n,ix)
    implicit none
    integer :: n
    integer :: ix(n)
    integer :: i
    do i=1,n
        ix(i)=i
    end do
end
