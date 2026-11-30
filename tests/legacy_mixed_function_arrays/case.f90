program check_bilinear
    implicit none
    real(8), external :: bilinear
    real(8) :: a(2,3),x(2),y(3)
    a=reshape([1d0,2d0,3d0,4d0,5d0,6d0],[2,3])
    x=[2d0,3d0]
    y=[4d0,5d0,6d0]
    print *,int(bilinear(2,3,x,a,y))
end program
function bilinear(m,n,x,a,y)
    implicit none
    integer :: m,n
    real(8) :: a(m,n),x(m),y(n)
    real(8) :: bilinear
    bilinear=dot_product(x,matmul(a,y))
end function
