program test
    implicit none
    integer :: n
    real(8) :: a(5), top

    a=[9d0,2d0,3d0,7d0,99d0]
    n=4
    call take_first(n,a,top)
    if(n/=3.or.top/=9d0.or.any(a/=[28d0,8d0,7d0,7d0,99d0])) stop 11
    print *,n,top,a
    call take_first(n,a,top)
    if(n/=2.or.top/=28d0.or.any(a/=[28d0,17d0,7d0,7d0,99d0])) stop 12
    print *,n,top,a
    n=1
    call take_first(n,a,top)
    if(n/=0.or.top/=28d0.or.any(a/=[28d0,17d0,7d0,7d0,99d0])) stop 13
    print *,n,top,a
end program

subroutine take_first(n,a,top)
    implicit none
    integer :: n
    real(8) :: a(*)
    real(8) :: top
    if(n<1) then
        print '(a)', 'No values remain.'
        stop 1
    end if
    top=a(1)
    if(n==1) then
        n=0
        return
    end if
    a(1)=a(n)
    n=n-1
    call transform(n,a)
end

subroutine transform(n,a)
    implicit none
    integer :: n
    real(8) :: a(n)
    call double_prefix(n,a)
    call double_prefix(n-1,a)
    a(n)=a(n)+1d0
end

subroutine double_prefix(n,a)
    implicit none
    integer :: n
    integer :: i
    real(8) :: a(n)
    do i=1,n
        a(i)=2d0*a(i)
    end do
end
