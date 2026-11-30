program test
    implicit none
    real(8) :: a(7)
    integer :: ix(7), unique_n
    a=[4d0,3d0,4d0,1d0,3d0,8d0,-77d0]
    ix=-99
    call retain_first(6,a,ix,unique_n)
    if(unique_n/=4.or.any(a/=[4d0,3d0,1d0,8d0,0d0,0d0,-77d0])) stop 1
    if(any(ix/=[3,2,1,4,0,0,-99])) stop 2
    print *,unique_n,a,ix
    call retain_first(0,a,ix,unique_n)
    if(unique_n/=0.or.any(a/=[4d0,3d0,1d0,8d0,0d0,0d0,-77d0])) stop 3
    if(any(ix/=[3,2,1,4,0,0,-99])) stop 4
    print *,unique_n,a,ix
end program

subroutine retain_first(n,x,idx,used)
    implicit none
    integer :: n
    real(8) :: x(n)
    integer :: idx(n)
    integer :: used,i
    real(8) :: work(n)
    used=0
    do i=1,n
        call add_unseen(used,work,idx,x(i))
    end do
    x(1:used)=work(1:used)
    x(used+1:n)=0d0
    idx(used+1:n)=0
end

subroutine add_unseen(n,x,idx,value)
    implicit none
    integer :: n
    real(8) :: x(*)
    integer :: idx(*)
    real(8) :: value
    integer :: le,hit,ge
    if(n>0) then
        call lookup(n,x,idx,value,le,hit,ge)
    else
        hit=0
        ge=1
    end if
    if(hit>0) return
    x(n+1)=value
    idx(n+1:ge+1:-1)=idx(n:ge:-1)
    idx(ge)=n+1
    n=n+1
end

subroutine lookup(n,x,idx,value,le,hit,ge)
    implicit none
    integer :: n
    real(8) :: x(n)
    integer :: idx(n)
    real(8) :: value
    integer :: le,hit,ge,i
    le=0
    hit=0
    ge=1
    i=1
    do
        if(i>n) return
        if(value==x(idx(i))) then
            hit=i
            ge=i+1
            return
        end if
        if(value<x(idx(i))) return
        le=i
        ge=i+1
        i=i+1
    end do
end
