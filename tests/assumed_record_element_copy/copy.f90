module records
    implicit none
    type :: result
        integer, allocatable :: indices(:)
        real(8), allocatable :: coeff(:)
        real(8) :: score
    end type
contains
    subroutine copy_neighbor(res,source,destination)
        type(result), intent(inout) :: res(:)
        integer, intent(in) :: source,destination
        res(destination)=res(source)
        res(source)=res(source)
        res(source)%score=3d0
    end subroutine
end module

program p
    use records
    implicit none
    type(result), allocatable :: arr(:)
    type(result) :: first,second
    allocate(arr(-4:-2))
    allocate(first%indices(2),first%coeff(2))
    allocate(second%indices(1),second%coeff(1))
    first%indices=8
    first%coeff=7d0
    first%score=6d0
    second%indices=11
    second%coeff=12d0
    second%score=13d0
    arr(-4)=first
    arr(-3)=second
    arr(-2)=second
    call copy_neighbor(arr,1,2)
    print *, lbound(arr,1), arr(-4)%indices(2), int(arr(-4)%coeff(2)), int(arr(-4)%score)
    print *, arr(-3)%indices(2), int(arr(-3)%coeff(2)), int(arr(-3)%score), int(arr(-2)%coeff(1))
end program
