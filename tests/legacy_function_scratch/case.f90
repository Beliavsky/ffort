program test_scratch
    implicit none
    real(kind=8), external :: row_energy
    real(kind=8) :: a(2,3)
    a=reshape([1d0,3d0,2d0,4d0,5d0,6d0],[2,3])
    print *,int(row_energy(2,3,a))
end program
function row_energy(m,n,a)
    implicit none
    integer :: m,n
    real(kind=8) :: a(m,n)
    real(kind=8) :: gram(m,m)
    real(kind=8) :: diagonal(m)
    real(kind=8) :: row_energy
    integer :: i
    gram=matmul(a,transpose(a))
    do i=1,m
        diagonal(i)=gram(i,i)
    end do
    row_energy=sum(diagonal)
end function
