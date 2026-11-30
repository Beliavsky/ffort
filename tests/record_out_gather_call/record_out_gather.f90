module dates
  implicit none
  interface set_alloc
    module procedure replace_days
  end interface
  type :: day
    integer :: y
  end type
contains
  pure subroutine replace_days(xx,yy,nsize)
    type(day),intent(in) :: xx(:)
    type(day),intent(out),allocatable :: yy(:)
    integer,intent(out),optional :: nsize
    integer :: count
    count=size(xx)
    allocate(yy(count))
    yy=xx
    if (present(nsize)) nsize=size(yy)
  end subroutine

  subroutine subset_days(yy)
    type(day),intent(out),allocatable :: yy(:)
    integer,allocatable :: ipos(:)
    allocate(yy(-1:1),ipos(3))
    yy(-1)%y=1999
    yy(0)%y=2001
    yy(1)%y=2017
    ipos=[1,-1,1]
    call set_alloc(yy(ipos),yy)
  end subroutine
end module
program verify
  use dates
  implicit none
  type(day),allocatable :: output(:)
  call subset_days(output)
  print '(3i8)',output(1)%y,output(2)%y,output(3)%y
end program
