module m_mixed
    implicit none
contains
    subroutine pass_columns(ld,m,a,y,t)
        integer, intent(in) :: ld,m
        real(8), intent(in) :: a(ld,m)
        real(8), intent(inout) :: y(ld)
        real(8), intent(out) :: t
        call update(ld,a,y,t)
    end subroutine

    subroutine update(ld,a,y,t)
        integer, intent(in) :: ld
        real(8), intent(in) :: a(ld,*)
        real(8), intent(inout) :: y(ld)
        real(8), intent(out) :: t
        t=dot_window(2,a(2,2),1,y(2),1)
        call add_window(2,-0.5d0,a(2,2),1,y(2),1)
    end subroutine

    real(8) function dot_window(n,x,incx,y,incy)
        integer :: n,i,incx,incy
        real(8) :: x(*)
        real(8) :: y(*)
        dot_window=0d0
        do i=1,n
            dot_window=dot_window+x(1+(i-1)*incx)*y(1+(i-1)*incy)
        end do
    end function

    subroutine add_window(n,alpha,x,incx,y,incy)
        integer :: n,i,incx,incy
        real(8) :: alpha
        real(8) :: x(*)
        real(8) :: y(*)
        do i=1,n
            y(1+(i-1)*incy)=y(1+(i-1)*incy)+alpha*x(1+(i-1)*incx)
        end do
    end subroutine
end module
program test_mixed
    use m_mixed
    implicit none
    real(8) :: a(4,2), before(4,2), y(4), t
    a=reshape([11d0,12d0,13d0,14d0,15d0,4d0,6d0,16d0],[4,2])
    before=a
    y=[71d0,8d0,12d0,72d0]
    call pass_columns(4,2,a,y,t)
    if(t/=104d0.or.any(y/=[71d0,6d0,9d0,72d0]).or.any(a/=before)) stop 1
    print *,t,y
end program
