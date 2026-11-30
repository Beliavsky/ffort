module store_matrix
    implicit none
contains
    function new_matrix(old, rows, cols) result(fresh)
        integer, pointer :: old(:,:), fresh(:,:)
        integer, intent(in) :: rows, cols
        integer :: keep_rows, keep_cols

        allocate(fresh(rows,cols))
        if (.not.associated(old)) return
        keep_rows = min(rows,size(old,1))
        keep_cols = min(cols,size(old,2))
        fresh(1:keep_rows,1:keep_cols) = old(1:keep_rows,1:keep_cols)
        deallocate(old)
    end function new_matrix
end module store_matrix

program check_matrix
    use store_matrix, only: new_matrix
    implicit none
    integer, pointer :: p(:,:), q(:,:)

    nullify(p)
    nullify(q)
    p => new_matrix(p,2,3)
    p = reshape([11,12,21,22,31,32],[2,3])
    q => new_matrix(p,3,2)
    if (associated(p) .or. .not.associated(q,q)) error stop 'owners'
    q(3,:) = 99
    print '(6i5)', q
    q => new_matrix(q,0,2)
    if (.not.associated(q) .or. associated(q,q)) error stop 'zero rows'
    print '(2i5)', size(q,1), size(q,2)
    q => new_matrix(q,3,0)
    if (.not.associated(q) .or. associated(q,q)) error stop 'zero columns'
    print '(2i5)', size(q,1), size(q,2)
    deallocate(q)
end program check_matrix
