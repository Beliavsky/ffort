module update_api
    implicit none
    interface
        subroutine update(x, failed)
            implicit none
            real, intent(inout) :: x(:)
            logical, intent(out) :: failed
        end subroutine
    end interface
end module

subroutine update(x, failed)
    implicit none
    real, intent(inout) :: x(:)
    logical, intent(out) :: failed
    x=2.0*x
    failed=.false.
end subroutine

program check_target
    use update_api, only: update
    implicit none
    real, target :: x(3)
    real, pointer :: left(:),right(:)
    logical :: failed
    left=>x(:1)
    right=>x(2:)
    x=[1.0,2.0,3.0]
    call update(x,failed)
    if (failed) error stop 'update failed'
    print '(3f8.2)',left(1),right(1),right(2)
end program
