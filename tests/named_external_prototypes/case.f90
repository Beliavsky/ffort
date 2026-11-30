module shapes_api
    implicit none
    interface
        subroutine stencil(data, weights)
            real, dimension(4), intent(in) :: data
            real, dimension(4,4), intent(out) :: weights
        end subroutine stencil
    end interface
    interface curve
        function point_curve(x)
            real, intent(in) :: x
            real :: point_curve
        end function point_curve
        function vector_curve(x)
            real, dimension(:), intent(in) :: x
            real, dimension(size(x)) :: vector_curve
        end function vector_curve
    end interface curve
end module shapes_api
program test_shapes_api
    use shapes_api, only: stencil, curve, vector_curve
    implicit none
    print '(i4)', 31
end program
