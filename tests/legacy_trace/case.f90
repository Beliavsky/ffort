program check_trace
    implicit none
    real(8), external :: diagonal_sum
    real(8) :: a(-1:1,4:6),tiny(0,0)
    a=reshape([1d0,2d0,3d0,4d0,5d0,6d0,7d0,8d0,9d0],[3,3])
    print *,int(diagonal_sum(3,a)),int(diagonal_sum(0,tiny))
end program
function diagonal_sum(n,a)
    implicit none
    integer :: n
    real(8) :: a(n,n)
    integer :: i
    real(8) :: diagonal_sum
    diagonal_sum=0d0
    do i=1,n
        diagonal_sum=diagonal_sum+a(i,i)
    end do
end function
