module model_constants
    implicit none
    integer, parameter :: wide=selected_int_kind(18)
    real(wide), parameter :: factor=0.25_wide
    type :: opaque
        real(wide), pointer :: data(:)
    end type
end module

program demo
    implicit none
    real(8) :: result
    call scale(8.0_8,result)
    print '(f8.2)',result
end program

subroutine scale(input,output)
    use model_constants
    implicit none
    real(wide), intent(in) :: input
    real(wide), intent(out) :: output
    output=factor*input
end subroutine
