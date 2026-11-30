module m_apply
    implicit none
contains
    subroutine apply(ld,n,a,weights,b,residual,info)
        integer :: ld,n,info
        real(8) :: a(ld,*)
        real(8) :: weights(*)
        real(8) :: b(ld)
        real(8) :: residual(ld)
        real(8) :: diag,t
        residual(1:n)=b(1:n)
        diag=a(2,2)
        a(2,2)=weights(1)
        t=coldot(n-1,a(2,2),1,residual(2),1)
        call update(n-1,t,a(2,2),1,residual(2),1)
        a(2,2)=diag
        info=0
    end subroutine

    real(8) function coldot(n,x,incx,y,incy)
        integer :: n,i,incx,incy
        real(8) :: x(*)
        real(8) :: y(*)
        coldot=0d0
        do i=1,n
            coldot=coldot+x(1+(i-1)*incx)*y(1+(i-1)*incy)
        end do
    end function

    subroutine update(n,s,x,incx,y,incy)
        integer :: n,i,incx,incy
        real(8) :: s
        real(8) :: x(*)
        real(8) :: y(*)
        do i=1,n
            y(1+(i-1)*incy)=y(1+(i-1)*incy)-s*x(1+(i-1)*incx)
        end do
    end subroutine
end module
program check_apply
    use m_apply
    implicit none
    real(8) :: a(4,2), before(4,2), b(4), residual(4), weights(2)
    integer :: info
    a=reshape([1d0,2d0,3d0,91d0,4d0,5d0,6d0,92d0],[4,2])
    before=a
    b=[7d0,8d0,9d0,93d0]
    residual=-5d0
    weights=[1d0,11d0]
    call apply(4,3,a,weights,b,residual,info)
    if(any(a/=before).or.any(b/=[7d0,8d0,9d0,93d0]).or.any(weights/=[1d0,11d0])) stop 1
    if(any(residual/=[7d0,-54d0,-363d0,-5d0]).or.info/=0) stop 2
    print *,info,residual
end program
