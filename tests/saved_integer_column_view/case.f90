module storage
    implicit none
    integer, pointer, save :: table(:,:), first(:), second(:)
contains
    subroutine setup(n)
        integer,intent(in) :: n
        allocate(table(n,2))
        table(:,1)=7
        table(:,2)=9
        first=>table(2:,1)
        second=>table(:,2)
    end subroutine
    subroutine update(value)
        integer,intent(out) :: value
        if(.not.associated(first).or..not.associated(second))error stop 1
        if(size(first)/=size(second)-1)error stop 2
        first=first+5
        second=second-3
        value=sum(table)
        if(any(table(2:,1)/=12).or.any(table(:,2)/=6))error stop 3
    end subroutine
    subroutine reset()
        deallocate(table)
        nullify(first)
        nullify(second)
        if(associated(first).or.associated(second))error stop 4
    end subroutine
end module

program columns
    use storage, only: setup, update, reset
    implicit none
    integer :: value
    call setup(1)
    call update(value)
    print '(i4)',value
    call reset()
    call setup(4)
    call update(value)
    print '(i4)',value
    call reset()
end program
