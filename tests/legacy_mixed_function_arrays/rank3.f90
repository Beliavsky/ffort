program check_rank3
    implicit none
    real(8), external :: weighted
    real(8) :: x(2), a(2,3), cube(2,3,2), y(3)
    x=[2d0,3d0]; y=[4d0,5d0,6d0]
    a=reshape([1d0,2d0,3d0,4d0,5d0,6d0],[2,3])
    cube(:,:,1)=a; cube(:,:,2)=2d0*a
    print *,int(weighted(2,3,x,a,cube,y))
end program
function weighted(n,m,x,a,cube,y)
    implicit none
    integer :: n,m
    real(8) :: cube(n,m,n),y(m),a(n,m),x(n)
    real(8) :: weighted
    weighted=dot_product(x,matmul(a+cube(:,:,2),y))
end function
