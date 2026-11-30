module flatInput
  implicit none
  type :: row
    integer :: key=1
    real :: weight=5.0
  end type
contains
  integer function pick(x) result(code)
    type(row), intent(in) :: x(-1:0)
    code=100*x(-1)%key+10*x(0)%key+int(x(0)%weight)
  end function
end module
program witness
  use flatInput, only: row,pick
  implicit none
  type(row),allocatable :: a(:)
  allocate(a(10:12))
  a(10)%key=2
  a(11)%key=3
  a(11)%weight=7
  a(12)%key=9
  write(*,'(i0)') pick(a)
end program
