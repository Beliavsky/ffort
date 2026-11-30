program check_flat_transpose
    implicit none
    real(8) :: a(7), empty(0)
    a=[1d0,2d0,3d0,4d0,5d0,6d0,91d0]
    call turn(2,3,a)
    print *,int(a)
    call turn(0,3,empty)
end program
subroutine turn(m,n,a)
    implicit none
    integer :: m,n,i,j
    real(8) :: a(m*n)
    real(8), allocatable :: work(:)
    allocate(work(m*n))
    do i=1,m
        do j=1,n
            work(j+(i-1)*n)=a(i+(j-1)*m)
        end do
    end do
    do i=1,m*n
        a(i)=work(i)
    end do
    deallocate(work)
end subroutine
