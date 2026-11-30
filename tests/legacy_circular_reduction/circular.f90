program test_circular
    implicit none
    real(8), parameter :: pi=3.141592653589793238462643d0
    real(8) :: x(5), answer
    x=[0d0,pi/2d0,pi,3d0*pi/2d0,99d0]
    call dispersion(4,x,answer)
    if(abs(answer-1d0)>1d-14.or.x(5)/=99d0) stop 1
    print *,answer
    x(1:4)=[0d0,0d0,pi/2d0,pi/2d0]
    call dispersion(4,x,answer)
    if(abs(answer-(1d0-sqrt(0.5d0)))>1d-14.or.x(5)/=99d0) stop 2
    print *,answer
    call dispersion(1,x,answer)
    if(answer/=0d0) stop 3
    print *,answer
end program

subroutine dispersion(n,x,r)
    implicit none
    integer :: n
    real(8) :: x(n)
    real(8) :: r,center,u,v
    call average(n,x,center)
    u=sum(cos(x(1:n)-center))
    v=sum(sin(x(1:n)-center))
    r=1d0-sqrt(u*u+v*v)/real(n,kind=8)
end subroutine

subroutine average(n,x,r)
    implicit none
    integer :: n
    real(8) :: x(n)
    real(8) :: r
    r=sum(x(1:n))/real(n,kind=8)
end subroutine
