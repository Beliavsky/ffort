pure subroutine solve_lower(n,a,b,x)
  implicit none
  integer, intent(in) :: n
  real(8), intent(in) :: a(n,n), b(n)
  real(8), intent(out) :: x(n)
  integer :: i
  do i=1,n
    x(i)=(b(i)-dot_product(a(i,1:i-1),x(1:i-1)))/a(i,i)
  end do
end subroutine

pure subroutine solve_upper(n,a,b,x)
  implicit none
  integer, intent(in) :: n
  real(8), intent(in) :: a(n,n), b(n)
  real(8), intent(out) :: x(n)
  integer :: i
  do i=n,1,-1
    x(i)=(b(i)-dot_product(a(i+1:n,i),x(i+1:n)))/a(i,i)
  end do
end subroutine

subroutine solve_factorized(n,a,b,x)
  implicit none
  integer, intent(in) :: n
  real(8), intent(in) :: a(n,n), b(n)
  real(8), intent(out) :: x(n)
  call solve_lower(n,a,b,x)
  call solve_upper(n,a,(x),x)
end subroutine

module scoped_chain
  implicit none
contains
  subroutine execute(n,b,x)
    integer, intent(in) :: n
    real(8), intent(in) :: b(n)
    real(8), intent(out) :: x(n)
    real(8) :: a(n,n),rhs(n)
    a=reshape([2d0,1d0,0d0,2d0],[n,n])
    rhs=b
    call solve_factorized(n,a,rhs,x)
    if (any(rhs/=b)) stop 3
  end subroutine
end module

program test_solve
  use scoped_chain
  implicit none
  real(8) :: b(2),x(2)
  b=[14d0,19d0]
  call execute(2,b,x)
  print *,x
end program
