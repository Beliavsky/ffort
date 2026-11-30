module actions
  implicit none
contains
  subroutine accumulate(tally)
    integer, intent(inout) :: tally
    integer :: i, j
    do i=1,3
      do j=8,9
        tally=tally+i
        if(j==8) goto 10
      end do
10    continue
      if(j/=8) error stop 21
      j=17
    end do
    if(i/=4) error stop 22
  end subroutine
end module

program witness
  use actions, only: accumulate
  implicit none
  integer :: tally
  tally=0
  call accumulate(tally)
  call accumulate(tally)
  if(tally/=12) error stop 23
  print '(i3)',tally
end program
