module example_sparse
  implicit none
  integer, parameter :: ig = selected_int_kind(9), sp = kind(1.0), dp = kind(1.0d0)
  type :: sparse_sp
    integer(ig) :: n, slots
    real(sp), dimension(:), pointer :: values
    integer(ig), pointer, dimension(:) :: rows
    integer(ig), pointer :: columns(:)
  end type sparse_sp
  type :: sparse_dp
    integer(ig) :: n
    real(dp), dimension(:), pointer :: values
  end type sparse_dp
end module example_sparse

program demonstration
  use example_sparse, only: ig
  implicit none
  print '(i0)', ig
end program demonstration
