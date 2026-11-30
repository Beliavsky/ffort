program test_merge_count
    implicit none
    integer :: n
    real(8) :: a(4),b(3),c(8)
    a=[1d0,2d0,2d0,5d0]
    b=[1d0,4d0,6d0]
    c=-99d0
    call merge_count(4,a,3,b,n,c)
    print *,n,int(c)
    call merge_count(0,a,0,b,n,c)
    print *,n,int(c)
end program

subroutine check_order(n,a,status)
    implicit none
    integer :: n,status,i
    real(8) :: a(n)
    status=0
    do i=2,n
        if(a(i)<a(i-1))then
            status=1
            return
        end if
    end do
end subroutine

subroutine merge_count(na,a,nb,b,nc,c)
    implicit none
    integer :: na,nb,nc,i,ia,ib,ncopy,status
    real(8) :: a(na),b(nb),c(na+nb)
    real(8) :: work(na+nb)
    ncopy=na
    call check_order(ncopy,a,status)
    if(status/=0)stop 5
    ncopy=nb
    call check_order(ncopy,b,status)
    if(status/=0)stop 6
    ia=1
    ib=1
    nc=0
    do i=1,na+nb
        nc=nc+1
        if(ia>na)then
            work(nc)=b(ib)
            ib=ib+1
        else if(ib>nb)then
            work(nc)=a(ia)
            ia=ia+1
        else if(a(ia)<=b(ib))then
            work(nc)=a(ia)
            ia=ia+1
        else
            work(nc)=b(ib)
            ib=ib+1
        end if
    end do
    c(1:nc)=work(1:nc)
end subroutine
