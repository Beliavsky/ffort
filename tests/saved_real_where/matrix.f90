module checked_matrix_math
  implicit none
contains
  function add_total(a) result(b)
    real, intent(in) :: a(2,3)
    real :: b(2,3)
    b=a+sum(a)
  end function add_total
end module

subroutine update_matrix(first)
  use checked_matrix_math, only: add_total
  implicit none
  logical, intent(in) :: first
  real :: den(2,3), a(2,3)
  real, parameter :: sentinel=-99.0
  real, save :: r(2,3)
  den=reshape([0.0,2.0,4.0,0.0,0.0,-8.0],[2,3])
  a=reshape([100.0,2.0,4.0,200.0,300.0,8.0],[2,3])
  if (first) then
    r(:,:)=sentinel
    where (den/=0.0) r=8.0/den
  else
    where (den==0.0) r=add_total(a)
  end if
  print '(6f8.1)', r
end subroutine update_matrix

program check_saved_where
  implicit none
  call update_matrix(.true.)
  call update_matrix(.false.)
end program
