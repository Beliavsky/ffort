subroutine fill_saved(first)
  implicit none
  integer, intent(in) :: first
  integer :: inputs(3)
  real(8), save :: accumulated(0:2)
  inputs=[first, first+1, first+2]
  accumulated(:)=inputs
  print '(3f8.1)', accumulated
  accumulated(:)=accumulated(:)+1.0
  print '(3f8.1)', accumulated
end subroutine fill_saved

program verify_section
  implicit none
  call fill_saved(4)
  call fill_saved(11)
end program verify_section
