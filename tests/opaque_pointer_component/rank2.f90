module example_sparse
  implicit none
  type :: sparse
    real, dimension(:,:), pointer :: values
  end type sparse
end module example_sparse
program demonstration
  implicit none
  print '(i0)', 1
end program demonstration
