module example_sparse
  implicit none
  type :: sparse
    real, dimension(:), pointer :: values
  end type sparse
end module example_sparse
program demonstration
  use example_sparse, only: sparse
  implicit none
  type(sparse) :: unused
  print '(i0)', 1
end program demonstration
