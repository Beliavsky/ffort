module tables
    implicit none
    integer, pointer, save :: matrix(:,:), lane(:)
contains
    subroutine start(n)
        integer,intent(in) :: n
        allocate(matrix(0:n-1,2:3))
        allocate(lane(n-1))
        matrix=3
        lane=2
    end subroutine
    subroutine collect(n,value)
        integer,intent(in) :: n
        integer,intent(out) :: value
        if(.not.associated(matrix).or..not.associated(lane))error stop 1
        if(size(matrix,1)/=n.or.size(lane)/=n-1)error stop 2
        if(lbound(matrix,1)/=0.or.lbound(matrix,2)/=2)error stop 3
        matrix(n-1,3)=7
        value=sum(matrix(:,3))+sum(lane)
    end subroutine
    subroutine finish()
        deallocate(matrix)
        deallocate(lane)
        if(associated(matrix).or.associated(lane))error stop 4
    end subroutine
end module

program owner
    use tables, only: start, collect, finish
    implicit none
    integer :: total
    call start(1)
    call collect(1,total)
    print '(i4)',total
    call finish()
    call start(4)
    call collect(4,total)
    print '(i4)',total
    call finish()
end program
