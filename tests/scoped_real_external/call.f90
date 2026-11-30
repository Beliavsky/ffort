program p
    implicit none
    real(8), external :: estimate
    real(8) :: left,right
    left=estimate(2)
    right=estimate(4)
    print *,int(left),int(right)
end program

real(8) function estimate(n) result(y)
    implicit none
    integer :: n
    real(8) :: x, series
    x=-real(n,kind=8)
    y=series(abs(x))+series(abs(x))
end function

real(8) function series(x) result(y)
    implicit none
    real(8) :: x
    real(8) :: coef(3)=[2d0,3d0,4d0]
    integer :: i
    y=0d0
    do i=1,3
        y=y*x+coef(i)
    end do
end function
