program test_scale
    implicit none
    real :: x(3), y(3), matrix(2,2)
    real(kind=8) :: cube(2,1,2)
    integer :: i(3)
    integer(kind=8) :: shifts(2,1,2)
    x=[1.0,-2.0,3.0]
    i=[1,2,-1]
    y=scale(x,i)
    print '(3f8.3)', y
    y=scale(i=i,x=2.0)
    print '(3f8.3)', y
    y=scale(x,-2_8)
    print '(3f8.3)', y
    matrix=reshape([1.0,2.0,3.0,4.0],[2,2])
    matrix=scale(matrix,1)
    print '(4f8.3)', matrix
    shifts=reshape([2_8,1_8,0_8,-1_8],[2,1,2])
    cube=scale(2.0_8,shifts)
    print '(4f8.3)', cube
    where (x>1.0) y=scale(x,-i)
    print '(3f8.3)', y
end program
