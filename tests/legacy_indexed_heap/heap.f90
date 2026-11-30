program test_heap
    implicit none
    real(8) :: a(6)
    integer :: idx(5), n, item
    a=[2d0,7d0,1d0,9d0,6d0,5d0]
    idx=[4,1,5,2,-99]
    n=4
    call take_maximum(n,a,idx,item)
    if(item/=4.or.n/=3.or.any(idx/=[2,1,5,2,-99])) stop 1
    print *,item,n,idx
    call take_maximum(n,a,idx,item)
    if(item/=2.or.n/=2.or.any(idx/=[5,1,5,2,-99])) stop 2
    print *,item,n,idx
    if(any(a/=[2d0,7d0,1d0,9d0,6d0,5d0])) stop 3
end program

subroutine take_maximum(n,a,idx,chosen)
    implicit none
    integer :: n
    real(8) :: a(*)
    integer :: idx(*)
    integer :: chosen
    if(n<1) then
        print '(a)', 'Empty index.'
        stop 1
    end if
    chosen=idx(1)
    if(n==1) then
        n=0
        return
    end if
    idx(1)=idx(n)
    n=n-1
    call promote_maximum(n,a,idx)
end

subroutine promote_maximum(n,a,idx)
    implicit none
    integer :: n
    real(8) :: a(*)
    integer :: idx(n)
    integer :: i,temp
    do i=2,n
        if(a(idx(i))>a(idx(1))) then
            temp=idx(1)
            idx(1)=idx(i)
            idx(i)=temp
        end if
    end do
end
