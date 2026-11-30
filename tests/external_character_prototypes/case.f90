module text_api
    interface
        function check(input, output, label)
            character(1), dimension(:), intent(in) :: input
            character(1), intent(out) :: output
            character(len=*), optional :: label
            logical :: check
        end function
    end interface
    interface
        subroutine workspace(x, p, note)
            real(8), dimension(:,:), target, intent(inout) :: x
            real(8), dimension(:,:), pointer :: p
            character(len=12), optional, intent(in) :: note
        end subroutine
    end interface
end module text_api
program verify_text_prototypes
    use text_api, only: check, workspace
    implicit none
    print '(i4)', 41
end program
