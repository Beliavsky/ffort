program test_vector_sums
    implicit none
    real(8) :: a(3), b(2), c(7), z(5), empty(0)
    a=[1d0,2d0,3d0]; b=[4d0,5d0]
    c=-99d0; z=-99d0
    call join(3,a,2,b,c)
    call linear_conv(3,a,2,b,z)
    print *,int(c),int(z)
    call join(0,empty,2,b,c)
    print *,int(c)
end program
subroutine join(m,a,n,b,c)
    implicit none
    integer :: m,n
    real(8) :: a(m),b(n),c(m+n)
    c(1:m)=a(1:m)
    c(m+1:m+n)=b(1:n)
end subroutine
subroutine linear_conv(m,a,n,b,c)
    implicit none
    integer :: m,n,j
    real(8) :: a(m),b(n),c(m+n-1)
    c(:)=0d0
    do j=1,n
        c(j:j+m-1)=c(j:j+m-1)+a(:)*b(j)
    end do
end subroutine
