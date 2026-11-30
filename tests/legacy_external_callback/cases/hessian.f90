program hessian_example
    implicit none
    external :: quadratic
    real(kind=8) :: point(2), hess(2,2)
    point = [2.0d0,-3.0d0]
    call hessian(quadratic,2,point,hess)
    if (any(abs(point-[2.0d0,-3.0d0]) > 1.0d-10)) error stop 1
    if (abs(hess(1,1)-4.0d0) > 1.0d-5) error stop 2
    if (abs(hess(1,2)-3.0d0) > 1.0d-5) error stop 3
    if (abs(hess(2,1)-3.0d0) > 1.0d-5) error stop 4
    if (abs(hess(2,2)-10.0d0) > 1.0d-5) error stop 5
    print *, hess(1,1), hess(1,2), hess(2,1), hess(2,2), point
end program

subroutine quadratic(n,x,f)
    implicit none
    integer, intent(in) :: n
    real(kind=8), intent(in) :: x(n)
    real(kind=8), intent(out) :: f
    f = 2.0d0*x(1)**2 + 3.0d0*x(1)*x(2) + 5.0d0*x(2)**2
end subroutine

subroutine hessian(fx,n,x,h)
    implicit none
    external :: fx
    integer :: n
    real(kind=8) :: x(n), h(n,n)
    real(kind=8) :: steps(n), stored(n)
    real(kind=8) :: f0,fp,fm,fpp,fpm,fmp,fmm
    integer :: i,j
    do i=1,n
        steps(i) = 1.0d-3
        stored(i) = x(i)
    end do
    call fx(n,x,f0)
    do i=1,n
        x(i) = stored(i) + steps(i)
        call fx(n,x,fp)
        x(i) = stored(i) - steps(i)
        call fx(n,x,fm)
        h(i,i) = (fp-2.0d0*f0+fm)/steps(i)**2
        x(i) = stored(i)
        do j=i+1,n
            x(i) = stored(i) + steps(i)
            x(j) = stored(j) + steps(j)
            call fx(n,x,fpp)
            x(j) = stored(j) - steps(j)
            call fx(n,x,fpm)
            x(i) = stored(i) - steps(i)
            call fx(n,x,fmm)
            x(j) = stored(j) + steps(j)
            call fx(n,x,fmp)
            h(i,j) = (fpp-fpm-fmp+fmm)/(4.0d0*steps(i)*steps(j))
            h(j,i) = h(i,j)
            x(i) = stored(i)
            x(j) = stored(j)
        end do
    end do
end subroutine
