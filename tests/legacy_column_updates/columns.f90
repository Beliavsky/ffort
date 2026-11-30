module m_column_updates
    implicit none
contains
    subroutine update(n,m,p,a,r,j,k)
        integer, intent(in) :: n,m,p,r,j,k
        real(8), intent(inout) :: a(m,p)
        call scale_vec(n,2d0,a(r,j),1)
        call add_vec(n,-0.5d0,a(r,j),1,a(r,k),1)
    end subroutine

    subroutine scale_vec(n,alpha,x,incx)
        integer :: n,i,incx
        real(8) :: alpha
        real(8) :: x(*)
        if(incx==1)then
            x(1:n)=alpha*x(1:n)
        else
            do i=1,n
                x(1+(i-1)*incx)=alpha*x(1+(i-1)*incx)
            end do
        end if
    end subroutine

    subroutine add_vec(n,alpha,x,incx,y,incy)
        integer :: n,i,incx,incy
        real(8) :: alpha
        real(8) :: x(*)
        real(8) :: y(*)
        do i=1,n
            y(1+(i-1)*incy)=y(1+(i-1)*incy)+alpha*x(1+(i-1)*incx)
        end do
    end subroutine
end module

program test_column_updates
    use m_column_updates
    implicit none
    real(8) :: a(4,2), before(4,2)
    a=reshape([17d0,1d0,2d0,18d0,19d0,10d0,20d0,20d0],[4,2])
    before=a
    call update(0,4,2,a,2,1,2)
    if(any(a/=before)) stop 1
    call update(2,4,2,a,2,1,2)
    if(any(a(:,1)/=[17d0,2d0,4d0,18d0])) stop 2
    if(any(a(:,2)/=[19d0,9d0,18d0,20d0])) stop 3
    print *,a
end program
