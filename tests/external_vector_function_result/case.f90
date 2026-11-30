module interfaces
  implicit none
  interface change
    function change_s(x)
      real, intent(in) :: x
      real :: change_s
    end function
    function change_v(x)
      real, intent(in) :: x(:)
      real :: change_v(size(x))
    end function
  end interface
end module
program witness
  use interfaces, only: change
  implicit none
  real :: x(4), out(2), empty(0)
  x=[1.0,2.0,3.0,4.0]
  out=change(x(4:2:-2))
  if (any(out/=[8.0,4.0])) error stop 1
  empty=change(empty)
  if (size(change(empty))/=0) error stop 2
  if (change(5.0)/=10.0) error stop 3
  print '(2f4.0)',out
end program
function change_v(x)
  implicit none
  real, intent(in) :: x(:)
  real :: change_v(size(x))
  change_v=x*2.0
end function
function change_s(x)
  implicit none
  real, intent(in) :: x
  real :: change_s
  change_s=x*2.0
end function
