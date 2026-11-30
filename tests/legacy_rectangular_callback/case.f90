program demo
    implicit none
    external model
    real(8) :: x(2), jmat(3,2)
    x = [2d0,-3d0]
    jmat = -50d0
    call differentiate(3,2,1d-6,model,x,jmat)
    if (any(x /= [2d0,-3d0])) stop 1
    print *, jmat
end program

subroutine model(m,n,x,y)
    implicit none
    integer :: m,n,i
    real(8) :: x(n),y(m)
    do i = 1,m
        y(i) = i*x(1)**2+x(2)*x(1)
    end do
end subroutine

subroutine differentiate(m,n,h,fun,x,jac)
    implicit none
    integer :: m,n,j
    real(8) :: h,x(n),jac(m,n),base(m),shifted(m),old
    external :: fun
    call fun(m,n,x,base)
    do j = 1,n
        old = x(j)
        x(j) = old+h
        call fun(m,n,x,shifted)
        x(j) = old
        jac(1:m,j) = (shifted(1:m)-base(1:m))/h
    end do
end subroutine
