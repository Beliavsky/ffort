program check_rectangular
    implicit none
    real(8) :: a(2,3)
    integer :: count
    a=reshape([1d0,0d0,0d0,4d0,2d0,3d0],[2,3])
    call count_work(2,3,a,count)
    print *,count
end program
subroutine count_work(m,n,a,count)
    implicit none
    integer :: m,n
    real(8) :: scratch(n,m)
    real(8) :: a(m,n)
    integer, intent(out) :: count
    integer(kind=8) :: totals(n)
    integer :: i,j
    scratch=transpose(a)
    do j=1,n
        totals(j)=0_8
        do i=1,m
            totals(j)=totals(j)+int(scratch(j,i),kind=8)
        end do
    end do
    count=int(sum(totals))
end subroutine
