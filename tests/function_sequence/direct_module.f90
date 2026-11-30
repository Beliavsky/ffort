module seq_m
  implicit none
contains
  integer function pick(b)
    integer, intent(in) :: b(-1:0,4:5)
    pick = b(-1,4) + 10*b(0,4) + 100*b(-1,5) + 1000*b(0,5)
  end function
  integer function forward(a)
    integer :: a(8)
    forward = pick(a(1:8:2))
  end function
  integer function fold(a)
    integer :: a(4)
    fold = sum(a)
  end function
end module
program test
  use seq_m
  implicit none
  integer :: a(8), b(2,2,2)
  a = [101,102,103,104,105,106,107,108]
  b = 0
  b(1,1,1)=12
  b(2,2,1)=8
  if (pick(a(1:8:2))/=118631) stop 1
  if (forward(a)/=118631) stop 2
  if (fold(b)/=20) stop 3
  print *, 'direct and forwarded ok'
end program
