module resizing
    implicit none
    interface enlarge
        module procedure grow, grow_vec
    end interface
contains
    function grow(old, nr, nc) result(new)
        integer, pointer :: old(:,:)
        integer,intent(in) :: nr,nc
        integer,pointer :: new(:,:)
        integer :: kept_rows, kept_cols
        allocate(new(nr,nc))
        if(associated(old))then
            kept_rows = min(nr,size(old,1))
            kept_cols = min(nc,size(old,2))
            new(1:kept_rows,1:kept_cols) = old(1:kept_rows,1:kept_cols)
            deallocate(old)
        end if
    end function
    function grow_vec(old, n) result(new)
        integer, pointer :: old(:)
        integer, intent(in) :: n
        integer, pointer :: new(:)
        integer :: kept
        allocate(new(n))
        if(associated(old))then
            kept = min(n,size(old))
            new(1:kept) = old(1:kept)
            deallocate(old)
        end if
    end function
end module
module saved_holder
    implicit none
    integer,pointer,save :: owner(:,:), col(:), vec(:)
contains
    subroutine initialize()
        allocate(owner(2,2))
        allocate(vec(1))
        vec = [ 7 ]
        owner(:,1)=[1,2]
        owner(:,2)=[3,4]
        col=>owner(:,2)
    end subroutine
    subroutine increase()
        use resizing, only: enlarge, grow
        owner=>enlarge(owner,4,2)
        vec=>enlarge(vec,2)
        vec(2)=8
        col=>owner(2:,2)
        owner(3:4,:)=5
    end subroutine
    subroutine validate()
        if(any(owner(1:2,1)/=[1,2]))error stop 1
        if(any(col/=[4,5,5]))error stop 2
        col=col+1
        if(any(owner(:,2)/=[3,5,6,6]))error stop 3
        print '(6i4)',owner(:,2),vec
    end subroutine
    subroutine finish()
        deallocate(owner)
        deallocate(vec)
        nullify(col)
    end subroutine
end module
program check
    use saved_holder, only: initialize, increase, validate, finish
    implicit none
    call initialize
    call increase
    call validate
    call finish
end program
