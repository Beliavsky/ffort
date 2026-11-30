program t
    implicit none
    real(8) :: a(9), z
    integer :: test, l, r
    do test=1,2
        z=-0d0
        if(test==2) z=0d0
        a=[91d0,92d0,z,-z,1d0,-z,7d0,8d0,99d0]
        call split_window(8,a)
        if(any(a/=[91d0,92d0,0d0,0d0,0d0,0d0,7d0,8d0,99d0])) stop 1
        print *,a
    end do
    call partition(1,a(8),l,r)
    if(l/=0.or.r/=2.or.a(8)/=8d0.or.a(9)/=99d0) stop 2
    print *,l,r,a
end program

subroutine split_window(n,a)
    implicit none
    integer :: n
    real(8) :: a(n)
    integer :: base, width, l, r
    base=3
    width=n-4
    call partition(width,a(base),l,r)
    if(l/=0) stop 1
    if(r/=width+1) stop 1
end subroutine

subroutine partition(n,a,l,r)
    implicit none
    integer :: n
    real(8) :: a(n)
    integer :: l, r
    real(8) :: key
    l=0
    r=n+1
    if(n==1) return
    key=a(1)
    a(l+1:r-1)=key
end subroutine
