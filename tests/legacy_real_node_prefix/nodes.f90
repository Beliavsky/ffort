program test
    implicit none
    real(8) :: x(5)
    x=-99d0
    call map_nodes(3,1d0,5d0,x)
    if(any(abs(x-[3d0+sqrt(2d0),3d0,3d0-sqrt(2d0),-99d0,-99d0])>1d-13)) stop 1
    print *,x
    call map_nodes(0,1d0,5d0,x)
    if(any(abs(x-[3d0+sqrt(2d0),3d0,3d0-sqrt(2d0),-99d0,-99d0])>1d-13)) stop 2
    print *,x
end program

subroutine map_nodes(n,a,b,x)
    implicit none
    integer :: n
    real(8) :: a,b
    real(8) :: x(n)
    call cosine_nodes(n,x)
    x(1:n)=(1d0-x(1:n))*a/2d0+(1d0+x(1:n))*b/2d0
end

subroutine cosine_nodes(n,x)
    implicit none
    integer :: n
    real(8) :: x(n)
    integer :: i
    real(8), parameter :: pi=3.141592653589793d0
    do i=1,n
        x(i)=cos(pi*real(i,kind=8)/real(n+1,kind=8))
    end do
    if(mod(n,2)==1) x((n+1)/2)=0d0
end
