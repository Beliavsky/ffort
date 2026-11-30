module model_services
    implicit none
    private
    public :: reject, add_offset
contains
    subroutine reject(message)
        character(*), intent(in) :: message
        write (*,'(a)') message
        stop 'invalid input'
    end subroutine

    integer function add_offset(value)
        integer, intent(in) :: value
        add_offset = value + 6
    end function
end module

integer function convert(value)
    use model_services, only : reject, add_offset
    implicit none
    integer, intent(in) :: value
    if (value == 0) call reject('zero rejected')
    convert = add_offset(value)
end function

program demonstration
    implicit none
    integer, external :: convert
    integer :: answer
    answer = convert(3)
    write (*,'(i2)') answer
end program
