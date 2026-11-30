module resize_real
    implicit none
    interface resize
        module procedure grow_vector, grow_matrix
    end interface
contains
    function grow_vector(old,n) result(fresh)
        real, pointer :: old(:), fresh(:)
        integer, intent(in) :: n
        integer :: k
        allocate(fresh(n))
        if (.not.associated(old)) return
        k=min(n,size(old))
        fresh(1:k)=old(1:k)
        deallocate(old)
    end function

    function grow_matrix(old,n,m) result(fresh)
        real, pointer :: old(:,:), fresh(:,:)
        integer, intent(in) :: n,m
        integer :: nr,nc
        allocate(fresh(n,m))
        if (.not.associated(old)) return
        nr=min(n,size(old,1))
        nc=min(m,size(old,2))
        fresh(1:nr,1:nc)=old(1:nr,1:nc)
        deallocate(old)
    end function
end module

module workspace
    implicit none
    real, pointer :: points(:), states(:,:), spare(:)
end module

subroutine advance()
    use resize_real, only: resize
    use workspace
    implicit none
    nullify(points,states,spare)
    allocate(points(2))
    allocate(states(2,2))
    points=[10.0,20.0]
    states(:,1)=[11.0,12.0]
    states(:,2)=[21.0,22.0]
    points=>resize(points,2*size(points))
    states=>resize(states,size(states,1),size(points))
    points(3:4)=[30.0,40.0]
    states(:,3)=3.0
    states(:,4)=4.0
    print '(2i3,4f7.1)', size(points), size(states,2), points
    print '(8f7.1)', states
    deallocate(points)
    deallocate(states)
end subroutine

program witness
    implicit none
    call advance
    call advance
end program
