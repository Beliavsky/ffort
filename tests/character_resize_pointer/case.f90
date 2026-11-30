module one_byte_pool
    implicit none
contains
    function next_buffer(old, count) result(new)
        character(1), pointer :: old(:), new(:)
        integer, intent(in) :: count
        integer :: ncopy, stat

        allocate(new(count), stat=stat)
        if (stat /= 0) error stop 'allocate'
        if (.not. associated(old)) return
        ncopy = min(size(old), count)
        new(1:ncopy) = old(1:ncopy)
        deallocate(old)
    end function next_buffer
end module one_byte_pool

program check_buffer
    use one_byte_pool, only: next_buffer
    implicit none
    character(1), pointer :: p(:), q(:)
    integer :: stat

    nullify(p)
    nullify(q)
    p => next_buffer(p, 4)
    p(1) = 'A'
    p(2) = ' '
    p(3) = achar(0)
    p(4) = 'z'
    q => next_buffer(p, 5)
    if (associated(p)) error stop 'old still associated'
    if (size(q) /= 5 .or. len(q) /= 1) error stop 'new shape'
    q(5) = '!'
    print '(5i5)', iachar(q(1)), iachar(q(2)), iachar(q(3)), iachar(q(4)), iachar(q(5))
    q => next_buffer(q, 0)
    if (.not. associated(q) .or. associated(q, q) .or. size(q) /= 0 .or. len(q) /= 1) error stop 'empty target'
    deallocate(q, stat=stat)
    if (stat /= 0 .or. associated(q)) error stop 'deallocate'
end program check_buffer
