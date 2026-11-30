pure subroutine forward_solve(n,a,b,x)
    implicit none
    integer, intent(in) :: n
    real(kind=8), intent(in) :: a(n,n)
    real(kind=8), intent(in) :: b(n)
    real(kind=8), intent(out) :: x(n)
    integer :: i
    do i=1,n
        x(i)=(b(i)-dot_product(a(i,1:i-1),x(1:i-1)))/a(i,i)
    end do
end subroutine
program check_solve
    implicit none
    real(kind=8) :: a(3,3),b(3),x(3)
    a=reshape([2d0,1d0,4d0,0d0,3d0,2d0,0d0,0d0,5d0],[3,3])
    b=[2d0,7d0,23d0]
    call forward_solve(3,a,b,x)
    write(*,'(3(i0,1x))') int(x)
end program
