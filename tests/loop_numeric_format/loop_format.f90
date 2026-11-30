program loop_format
  implicit none
  integer :: i
  do i=1,2
    write(*,910) i
    910 format('value=',i0)
  end do
end program
