subroutine seed_row(n,i,a)
  implicit none
  integer :: n,i
  real(8) :: a(n)
  a(1:n)=0d0
  if (i>=1 .and. i<=n) a(i)=1d0
end subroutine
program verify
implicit none
real(8) :: x(5)
integer :: i
x=41d0
i=2
call seed_row(3,i,x)
write(*,'(5f8.2)') x
call seed_row(3,0,x)
write(*,'(5f8.2)') x
call seed_row(3,4,x)
write(*,'(5f8.2)') x
call seed_row(0,1,x)
write(*,'(5f8.2)') x
write(*,'(i8)') i
end program
