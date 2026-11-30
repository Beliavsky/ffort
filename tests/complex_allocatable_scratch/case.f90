module workspace
    implicit none
contains
    function twisted_sum(n) result(z)
        integer, intent(in) :: n
        complex :: z
        complex, allocatable :: work(:)

        allocate(work(-1:n-2))
        work = (1.0,2.0)
        work(0) = 4.0
        work(1) = (2.0,-1.0)
        z = work(-1) + work(0) + work(1)
        deallocate(work)
    end function twisted_sum
end module workspace

program scratch_arrays
    use workspace, only: twisted_sum
    implicit none
    complex :: z
    complex(kind=8), allocatable :: m(:,:), t(:,:,:)
    integer :: stat

    z = twisted_sum(3)
    print '(2f8.2)', real(z), aimag(z)
    if (allocated(m)) error stop 'premature allocation'
    allocate(m(2,2), stat=stat)
    if (stat /= 0 .or. .not.allocated(m)) error stop 'allocate matrix'
    m = (2.0_8,3.0_8)
    m(:,2) = (1.0_8,-1.0_8)
    print '(2f8.2)', real(m(2,2)), aimag(m(2,2))
    deallocate(m, stat=stat)
    if (stat /= 0 .or. allocated(m)) error stop 'deallocate matrix'
    allocate(t(2,1,3))
    t = (5.0_8,7.0_8)
    t(2,1,2:3) = t(1,1,1:2) * (0.0_8,1.0_8)
    print '(2f8.2)', real(t(2,1,3)), aimag(t(2,1,3))
    deallocate(t)
    allocate(t(0,1,3))
    print '(3i5)', size(t,1), size(t,2), size(t,3)
    deallocate(t)
end program scratch_arrays
