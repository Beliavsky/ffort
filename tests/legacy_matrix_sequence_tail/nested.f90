program demo
    implicit none
    real(8) :: a(2,3)
    a=reshape([1d0,2d0,3d0,4d0,5d0,6d0],[2,3])
    call outer(3,a)
    print *,int(a)
end program

subroutine outer(n,a)
    implicit none
    integer :: n,l,r
    integer,parameter :: leading=2
    real(8) :: a(leading,n)
    call part(n-1,a(1,2),l,r)
    print *,l,r
end subroutine

subroutine part(n,a,l,r)
    implicit none
    integer :: n,l,r
    integer,parameter :: leading=2
    real(8) :: a(leading,n)
    a(1,1)=a(1,1)+100d0
    l=1
    r=n+1
end subroutine
