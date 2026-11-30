module stripes
    implicit none
    private
    public :: exercise
    integer, pointer, save :: stripe(:,:)
    interface swap_adjacent
        module procedure update_pair
    end interface
contains
    subroutine exercise()
        integer :: j, start
        allocate(stripe(3,3))
        stripe(:,1)=[11,12,13]
        stripe(:,2)=[21,22,23]
        stripe(:,3)=[31,32,33]
        start=2
        do j=1,2
            call swap_adjacent(stripe(start:,j), stripe(start:,j+1))
        end do
        if(any(stripe(:,1)/=[11,22,23]))error stop 1
        if(any(stripe(:,2)/=[21,32,33]))error stop 2
        if(any(stripe(:,3)/=[31,14,15]))error stop 3
        print '(9i4)',stripe
        deallocate(stripe)
    end subroutine
    subroutine update_pair(left,right)
        integer, intent(inout) :: left(:)
        integer, intent(inout) :: right(:)
        integer :: old(size(left))
        old=left
        left=right
        right=old+1
    end subroutine
end module
program verify_stripes
    use stripes, only: exercise
    implicit none
    call exercise()
end program
