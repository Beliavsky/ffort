module m
    implicit none
    type :: subset_reg_results
        integer, allocatable :: ivar(:)
        real(8), allocatable :: coeff(:)
        real(8) :: sse
    end type
contains
    subroutine initialize(res,other)
        type(subset_reg_results), intent(inout) :: res(:),other(:)
        write(*,*) "entered"
        res(1)%sse=3d0
        other(1)%sse=4d0
    end subroutine
end module
program p
    use m
    implicit none
    type(subset_reg_results),allocatable :: r(:)
    type(subset_reg_results) :: seed
    allocate(r(-4:-3))
    allocate(seed%ivar(2),seed%coeff(2))
    seed%ivar=8
    seed%coeff=7d0
    seed%sse=6d0
    r(-4)=seed
    r(-3)=seed
    r(-3)%sse=9d0
    call initialize(r,r)
    write(*,'(5(i0,1x))') lbound(r,1),r(-4)%ivar(1),int(r(-4)%coeff(1)),int(r(-4)%sse),int(r(-3)%sse)
end program
