module grid_api
    interface
        function double_grid(g) result(fine)
            real(8), dimension(:,:), intent(in) :: g
            real(8), dimension(2*size(g,1)-1,(size(g,2)+1)/2) :: fine
        end function
    end interface
    interface
        function coefficients(left, right) result(weights)
            integer, intent(in) :: left, right
            real, dimension(left+right+1) :: weights
        end function
    end interface
end module grid_api
program verify_grid_headers
    use grid_api, only: double_grid, coefficients
    implicit none
    print '(i4)', 71
end program
