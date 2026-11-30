module checks
    implicit none
    integer, save :: hidden = 0
contains
    subroutine require(ok, description)
        logical, intent(in) :: ok
        character(*), intent(in) :: description
        if (.not. ok) then
            write (*,*) description
            stop 'bad values'
        end if
    end subroutine
end module
module helper_api
    implicit none
    interface erf
        function middle(x)
            real, intent(in) :: x(:)
            real :: middle(size(x))
        end function
    end interface
    interface leaf
        function shifted(x, workspace)
            real, intent(in) :: x(:)
            real, optional, intent(out) :: workspace(:)
            real :: shifted(size(x))
        end function
    end interface
end module
