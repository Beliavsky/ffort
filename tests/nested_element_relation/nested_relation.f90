module m_dates
  implicit none
  interface operator(<)
    module procedure earlier
  end interface
  interface operator(==)
    module procedure same
  end interface
  interface operator(/=)
    module procedure not_same
  end interface
  type :: day
    integer :: serial=0
  end type
  type :: stamp
    type(day) :: calendar,clock
  end type
contains
  elemental logical function earlier(a,b)
    type(stamp),intent(in):: a,b
    earlier=a%calendar%serial < b%calendar%serial
  end function
  elemental logical function same(a,b)
    type(stamp),intent(in):: a,b
    same=a%calendar%serial==b%calendar%serial
  end function
  elemental logical function not_same(a,b)
    type(stamp),intent(in):: a,b
    not_same=a%calendar%serial/=b%calendar%serial
  end function
  logical function all_same(xx,yy)
    type(stamp),intent(in):: xx(:),yy(:)
    integer:: i
    all_same=.false.
    if(size(xx)/=size(yy))return
    do i=1,size(xx)
      if(xx(i)/=yy(i))return
    end do
    all_same=.true.
  end function
  pure integer function find(dates,wanted)
    type(stamp),intent(in):: dates(:),wanted
    integer:: j
    find=0
    if(wanted < dates(1))return
    do j=1,size(dates)
       if(dates(j) == wanted)then
          find=j
          return
       end if
    end do
  end function
end module
program main
  use m_dates
  implicit none
  type(stamp),allocatable:: days(:),other(:)
  type(stamp):: key
  allocate(days(2),other(2))
  days(1)%calendar%serial=1
  days(2)%calendar%serial=2
  other(1)%calendar%serial=1
  other(2)%calendar%serial=2
  key%calendar%serial=2
  print '(i0)',find(days,key)
  key%calendar%serial=0
  print '(i0)',find(days,key)
  print '(l1)',all_same(days,other)
  other(2)%calendar%serial=3
  print '(l1)',all_same(days,other)
end program
