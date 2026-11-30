module opt_signatures
    interface
        function solve(n, minimum, found, objective, derivative)
            integer, intent(in) :: n
            real, intent(out) :: minimum
            logical, intent(out) :: found
            real, dimension(n) :: solve
            interface
                function objective(t)
                    real, intent(in) :: t
                    real :: objective
                end function objective
                subroutine derivative(t, y, dydt)
                    real(8), intent(in) :: t
                    complex(8), dimension(:), intent(in) :: y
                    complex(8), dimension(:), intent(out) :: dydt
                end subroutine derivative
            end interface
        end function solve
    end interface
end module opt_signatures
program verify_signature
    use opt_signatures, only: solve
    implicit none
    print '(i4)', 37
end program
