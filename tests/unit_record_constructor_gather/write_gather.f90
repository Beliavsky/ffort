module date_mdy_mod
implicit none
type :: date_mdy
  integer :: month=0,day=0,year=0
end type
contains
subroutine range_line(dates)
type(date_mdy), intent(in) :: dates(:)
integer :: ndays,outu_
outu_ = 6
ndays = size(dates)
if (ndays < 1) return
write (outu_,"('date range',2(',',2(i2.2,'/'),i4.4),',#obs,',i0)") dates([1,ndays]),ndays
end subroutine
end module
program verify
use date_mdy_mod, only: date_mdy,range_line
implicit none
type(date_mdy), allocatable :: dates(:),single(:),empty(:)
allocate(dates(3),single(1),empty(0))
dates(1)%month=2
dates(1)%day=16
dates(1)%year=2001
dates(2)%month=3
dates(2)%day=19
dates(2)%year=2002
dates(3)%month=4
dates(3)%day=29
dates(3)%year=2003
single(1)%month=11
single(1)%day=4
single(1)%year=1999
call range_line(dates)
call range_line(single)
call range_line(empty)
end program
