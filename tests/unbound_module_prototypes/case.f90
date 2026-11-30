module kinds_for_minimize
    integer, parameter :: rk = kind(1.0)
end module
module minimize_api
    implicit none
    interface
        subroutine minimize(points, values, steps, score)
            use kinds_for_minimize
            real(rk), dimension(:,:), intent(inout) :: points
            real(rk), dimension(:), intent(out) :: values
            integer, intent(inout) :: steps
            interface
                function score(x)
                    use kinds_for_minimize
                    real(rk), dimension(:), intent(in) :: x
                    real(rk) :: score
                end function score
            end interface
        end subroutine minimize
    end interface
    interface
        function missing_scalar(x)
            real, intent(in) :: x
            real :: missing_scalar
        end function
    end interface
end module minimize_api
program verify_declarations
    use minimize_api, only: minimize, missing_scalar
    implicit none
    print '(i4)', 17
end program
