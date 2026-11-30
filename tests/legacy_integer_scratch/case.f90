program check_integer_scratch
    implicit none
    real(8) :: a(2,3)
    integer :: count
    a=reshape([1d0,0d0,0d0,4d0,2d0,3d0],[2,3])
    call count_columns(2,3,a,count)
    print *,count
end program
subroutine count_columns(m,n,a,count)
    implicit none
    integer :: m,n
    real(8) :: a(m,n)
    integer, intent(out) :: count
    integer :: col(n),j
    do j=1,n
        col(j)=int(a(1,j))
    end do
    count=sum(col)
end subroutine
