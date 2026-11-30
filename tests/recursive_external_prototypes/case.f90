module declaration_profiles
    interface
        recursive subroutine build(points, order)
            real, dimension(:), intent(in) :: points
            integer, dimension(:), intent(out) :: order
        end subroutine build
    end interface
    interface interpolate
        recursive function interp_grid(grid) result(answer)
            real, dimension(:), intent(in) :: grid
            real, dimension(size(grid)) :: answer
        end function interp_grid
    end interface interpolate
end module declaration_profiles
program inspect_declarations
    use declaration_profiles, only: build, interpolate
    implicit none
    print '(i4)', 63
end program
