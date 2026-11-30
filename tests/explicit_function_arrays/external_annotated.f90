program checks
  implicit none
  integer(8), external :: pick
  integer(8) :: a(4)
  real :: b(2,2,2)
  a(3)=9007199254740993_8
  b(1,1,2)=1.0
  if (pick(a(1:4:2),b)/=9007199254740994_8) stop 1
  print *, 'external section ok'
end program checks
function pick(a,b) result(r)
  implicit none
  integer(8), intent(in) :: a(2)
  real, intent(in) :: b(2,2,2)
  integer(8) :: r
  r = a(2) + int(b(1,1,2),kind=8)
end function pick
