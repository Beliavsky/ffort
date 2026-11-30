module transforms
    implicit none
contains
    function scale_masked(x, mask) result(out)
        real, intent(in) :: x(:)
        logical, intent(in) :: mask(:)
        real :: out(size(x))
        out = unpack(scale(pack(x, mask)), mask, 0.0)
    end function
    function scale(x) result(out)
        real, intent(in) :: x(:)
        real :: out(size(x))
        real, allocatable :: work(:)
        allocate(work(size(x)))
        work(:) = 2.0*x
        do
            work(:) = work(:) + 1.0
            exit
        end do
        out = work
        deallocate(work)
    end function
end module

program witness
    use transforms, only: scale_masked
    implicit none
    real :: x(4), out(4)
    logical :: mask(4)
    x = [1.0, 2.0, 3.0, 4.0]
    mask = [.true., .false., .true., .false.]
    out = -1.0
    where(mask)
        out = scale_masked(x, mask)
    elsewhere
        out = -2.0
    end where
    print '(4f7.2)', out
end program
