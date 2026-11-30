program demo
implicit none
real(8) :: a(3,3),b(3),x(3),y(3)
a=reshape([2d0,91d0,92d0,1d0,3d0,93d0,-1d0,2d0,4d0],[3,3])
b=[-6d0,-3d0,51d0]
call transpose_solve(3,a,b,y)
print *, y
call double_solve(3,a,b,x)
print *, x, b, a(2,1), a(3,1), a(3,2)
end program
subroutine double_solve(n,a,b,x)
implicit none
integer :: n
real(8) :: a(n,n), b(n), x(n)
call transpose_solve(n,a,b,x)
call solve(n,a,(x),x)
end subroutine
subroutine transpose_solve(n,a,b,x)
implicit none
integer :: n, i
real(8) :: a(n,n), b(n), x(n)
do i=1,n
  x(i)=(b(i)-dot_product(x(1:i-1),a(1:i-1,i)))/a(i,i)
end do
end subroutine
subroutine solve(n,a,b,x)
implicit none
integer :: n, i
real(8) :: a(n,n),b(n),x(n)
do i=n,1,-1
  x(i)=(b(i)-dot_product(a(i,i+1:n),x(i+1:n)))/a(i,i)
end do
end subroutine
