module m_dates
  implicit none
  integer, parameter :: months_in_year=12
  type :: date
    integer :: month=1, year=2000
  end type
contains
  function last_days(dates) result(ipos)
    type(date), intent(in) :: dates(:)
    integer, allocatable :: ipos(:)
    call last_pos(dates%month + months_in_year*dates%year,ipos)
  end function

  subroutine last_pos(ivec,ipos)
    integer, intent(in) :: ivec(:)
    integer, intent(out), allocatable :: ipos(:)
    integer :: scratch(size(ivec)),i,n,m
    n=size(ivec)
    m=0
    do i=1,n-1
      if(ivec(i)/=ivec(i+1))then
        m=m+1
        scratch(m)=i
      end if
    end do
    if(n>0)then
      m=m+1
      scratch(m)=n
    end if
    allocate(ipos(m))
    ipos=scratch(:m)
  end subroutine
end module

program demo
  use m_dates
  implicit none
  type(date), allocatable :: dates(:),empty(:)
  integer, allocatable :: selected(:)
  allocate(dates(4),empty(0))
  dates(2)%month=1
  dates(3)%month=3
  dates(4)%month=3
  selected=last_days(dates)
  print '(2i6)',selected
  selected=last_days(empty)
  print '(i6)',size(selected)
end program
