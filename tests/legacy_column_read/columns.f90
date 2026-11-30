module m_column_input
    implicit none
contains
    subroutine reductions(n,lda,m,a,offset,col,r,d)
        integer, intent(in) :: n,lda,m,offset,col
        real(8), intent(in) :: a(lda,m)
        real(8), intent(out) :: r,d
        r=norm_window(n,a(offset,col),1)
        d=pair_dot(n,a(offset,col),1,a(offset,1),1)
    end subroutine

    real(8) function norm_window(n,x,inc)
        integer :: n,inc,i
        real(8) :: x(*)
        real(8) :: s,ssq
        s=0d0
        ssq=0d0
        do i=1,n*inc,inc
            s=max(s,abs(x(i)))
        end do
        if(s>0d0)then
            do i=1,n*inc,inc
                ssq=ssq+(x(i)/s)**2
            end do
        end if
        norm_window=s*sqrt(ssq)
    end function

    real(8) function pair_dot(n,x,incx,y,incy)
        integer :: n,incx,incy,i
        real(8) :: x(*)
        real(8) :: y(*)
        pair_dot=0d0
        do i=1,n
            pair_dot=pair_dot+x(1+(i-1)*incx)*y(1+(i-1)*incy)
        end do
    end function
end module

program test_read_columns
    use m_column_input
    implicit none
    real(8) :: a(4,2), before(4,2), r,d,s
    integer :: k
    do k=-600,600,1200
        s=2d0**k
        a=reshape([10d0,2d0,3d0,40d0,91d0,3*s,4*s,92d0],[4,2])
        before=a
        call reductions(0,4,2,a,2,2,r,d)
        if(r/=0d0.or.d/=0d0) stop 1
        call reductions(2,4,2,a,2,2,r,d)
        if(r/s/=5d0.or.d/s/=18d0.or.any(a/=before)) stop 2
        print *,k,r/s,d/s
    end do
end program
