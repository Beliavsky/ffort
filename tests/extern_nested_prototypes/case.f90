module row_types
    type :: row
        integer :: label
    end type row
end module row_types
module step_api
    interface
        recursive subroutine stepper(state, advance)
            use row_types
            type(row), intent(inout) :: state
            interface
                subroutine advance(x, derivative)
                    real, dimension(:), intent(inout) :: x
                    interface
                        function derivative(t) result(y)
                            real, intent(in) :: t
                            real :: y
                        end function derivative
                    end interface
                end subroutine advance
            end interface
        end subroutine stepper
    end interface
end module step_api
program check_nested
    use step_api, only: stepper
    implicit none
    print '(i4)', 79
end program
