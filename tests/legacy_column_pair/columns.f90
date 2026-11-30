module m_slotted_pairs
    implicit none
contains
    subroutine swap_prefix(n,lda,p,a,j,k)
        integer, intent(in) :: n,lda,p,j,k
        real(8), intent(inout) :: a(lda,p)
        call exchange_strided(n,a(1,j),1,a(1,k),1)
    end subroutine

    subroutine exchange_strided(n,x,incx,y,incy)
        integer :: n,i,ix,iy,incx,incy
        real(8) :: x(*)
        real(8) :: y(*)
        real(8) :: tmp
        ix=1
        iy=1
        if(incx<0) ix=1+(1-n)*incx
        if(incy<0) iy=1+(1-n)*incy
        do i=1,n
            tmp=x(ix)
            x(ix)=y(iy)
            y(iy)=tmp
            ix=ix+incx
            iy=iy+incy
        end do
    end subroutine
end module

program test_column_prefix
    use m_slotted_pairs
    implicit none
    real(8) :: a(4,3)
    a=reshape([1d0,2d0,3d0,4d0,5d0,6d0,7d0,8d0,9d0,10d0,11d0,12d0],[4,3])
    call swap_prefix(0,4,3,a,1,3)
    call swap_prefix(3,4,3,a,1,3)
    if(any(a(:,1)/=[9d0,10d0,11d0,4d0])) stop 1
    if(any(a(:,2)/=[5d0,6d0,7d0,8d0])) stop 2
    if(any(a(:,3)/=[1d0,2d0,3d0,12d0])) stop 3
    print *,a
end program
