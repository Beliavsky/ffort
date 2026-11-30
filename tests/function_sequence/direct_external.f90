program test
  implicit none
  integer, external :: pick
  integer :: a(8)
  a = [101,102,103,104,105,106,107,108]
  if (pick(a(1:8:2))/=118631) stop 1
  print *, 'external sequence ok'
end program
integer function pick(b)
  implicit none
  integer :: b(-1:0,4:5)
  pick = b(-1,4) + 10*b(0,4) + 100*b(-1,5) + 1000*b(0,5)
end function
