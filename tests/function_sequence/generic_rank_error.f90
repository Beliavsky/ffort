module seq_g
  implicit none
  private
  public :: pick
  interface pick
    module procedure pick_mat
  end interface
contains
  integer function pick_mat(b)
    integer, intent(in) :: b(2,2)
    pick_mat = sum(b)
  end function
end module
program test
  use seq_g
  implicit none
  integer :: a(4)
  a = [1,2,3,4]
  print *, pick(a)
end program
