program check_matrix_count
    implicit none
    integer, external :: nonzeros
    real(kind=8) :: a(3,2)
    a=reshape([2d0,0d0,4d0,0d0,3d0,2d0],[3,2])
    print *,nonzeros(3,2,a)
end program
function nonzeros(m,n,a)
    implicit none
    integer :: m,n
    real(kind=8) :: a(m,n)
    integer :: i,j,nonzeros
    nonzeros=0
    do j=1,n
        do i=1,m
            if(a(i,j)/=0d0) nonzeros=nonzeros+1
        end do
    end do
end function
