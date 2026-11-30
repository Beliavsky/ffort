module m_dates
  implicit none
  type :: date
    integer :: month=1, day=1, year=2000
  end type
contains
  elemental function date_range(d1,d2,delim) result(str)
    type(date), intent(in) :: d1,d2
    character(len=*), intent(in), optional :: delim
    character(len=21) :: str
    character(len=10) :: delim_
    if (present(delim)) then
       delim_ = trim(delim)
    else
       delim_ = ":"
    end if
    write (str,"(2(i2.2,'/'),i4.4,a,2(i2.2,'/'),i4.4)") d1,trim(delim_),d2
  end function

  function local_range(d1,d2,n) result(str)
    type(date), intent(in) :: d1,d2
    integer, intent(in) :: n
    type(date) :: left,right
    character(len=40) :: str
    left=d1
    right=d2
    write (str,"('#obs=',i0,1x,2(i2.2,'/'),i4.4,':',2(i2.2,'/'),i4.4)") n,left,right
  end function
end module
program demo
  use m_dates
  implicit none
  type(date) :: a,b
  a=date(3,14,2024)
  b=date(12,31,2025)
  print '(a)',date_range(a,b)
  print '(a)',date_range(a,b,"/")
  print '(a)',trim(local_range(a,b,3))
end program
