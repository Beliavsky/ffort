subroutine report_values(n,a,title)
  implicit none
  integer :: n
  integer :: a(n)
  character(*) :: title
  integer :: first,last
  if(len_trim(title)>0) write(*,'(a)') trim(title)
  do first=1,n,3
    last=min(first+2,n)
    write(*,'(3i5)') a(first:last)
  end do
end subroutine
program verify
  implicit none
  integer :: a(5)
  a=[1,-2,3,-4,75]
  call report_values(4,a,'integer vector')
  call report_values(0,a,'empty')
  if(any(a/=[1,-2,3,-4,75])) stop 1
end program
