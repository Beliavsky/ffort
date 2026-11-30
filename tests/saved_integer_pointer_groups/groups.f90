module buffers
    implicit none
    private
    public :: exercise
    integer, pointer, save :: owner(:,:), work(:), view(:)
contains
    subroutine exercise()
        integer :: round
        do round=1,2
            allocate(owner(2,2))
            allocate(work(3))
            owner(:,:)=round
            work(:)=round+2
            view=>owner(:,2)
            print '(5i4)',view,work
            deallocate(owner,work)
            nullify(owner,work,view)
            if(associated(owner).or.associated(work).or.associated(view))error stop 1
        end do
    end subroutine
end module
program test_groups
    use buffers, only: exercise
    implicit none
    call exercise()
end program
