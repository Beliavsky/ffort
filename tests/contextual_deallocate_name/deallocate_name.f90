module resetters
    implicit none
    type :: result
        integer, allocatable :: ivar(:)
        real(8), allocatable :: coeff(:)
    end type
contains
    elemental subroutine deallocate(res)
        type(result),intent(out) :: res
    end subroutine deallocate
end module
program witness
    use resetters
    implicit none
    type(result) :: r
    allocate(r%ivar(2),r%coeff(2))
    call deallocate(r)
    if (allocated(r%ivar).or.allocated(r%coeff)) error stop 1
    allocate(r%ivar(2))
    deallocate(r%ivar)
    if (allocated(r%ivar)) error stop 2
    print *, 1
end program
