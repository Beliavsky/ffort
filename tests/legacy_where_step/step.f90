program test_step
    implicit none
    real(8) :: x(7), y(7)
    x=[0d0,1d0,2d0,3d0,4d0,5d0,99d0]
    y=-77d0
    call classify(3d0,6,x,y)
    if(any(y/=[1d0,1d0,1d0,2d0,3d0,3d0,-77d0])) stop 1
    print *,y
    call classify(3d0,0,x,y)
    if(any(y/=[1d0,1d0,1d0,2d0,3d0,3d0,-77d0])) stop 2
    y=-77d0
    call select_only(3d0,6,x,y)
    if(any(y/=[1d0,1d0,1d0,-77d0,-77d0,-77d0,-77d0])) stop 3
    print *,y
    call select_only(0d0,6,x,y)
    if(any(y/=[1d0,1d0,1d0,-77d0,-77d0,-77d0,-77d0])) stop 4
    if(any(x/=[0d0,1d0,2d0,3d0,4d0,5d0,99d0])) stop 5
end program

subroutine classify(t,n,x,y)
    implicit none
    real(8) :: t
    integer :: n
    real(8) :: x(n)
    real(8) :: y(n)
    where(x<t)
        y=1d0
    else where(x==t)
        y=2d0
    else where
        y=3d0
    end where
end subroutine

subroutine select_only(t,n,x,y)
    implicit none
    real(8) :: t
    integer :: n
    real(8) :: x(n)
    real(8) :: y(n)
    where(x<t) y=1d0
end subroutine
