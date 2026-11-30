subroutine relay(input, callback)
    implicit none
    real, intent(in), dimension(:) :: input
    interface
        function callback(x)
            real, intent(in), dimension(:) :: x
            real, dimension(size(x)) :: callback
        end function
    end interface
    real :: local_result(size(input))
    local_result(:) = callback(input(:))
    print '(3f7.2)', local_result
end subroutine
