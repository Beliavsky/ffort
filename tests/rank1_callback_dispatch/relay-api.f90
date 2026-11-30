module relay_api
    implicit none
    interface
        subroutine relay(input, callback)
            real, intent(in), dimension(:) :: input
            interface
                function callback(x)
                    real, intent(in), dimension(:) :: x
                    real, dimension(size(x)) :: callback
                end function
            end interface
        end subroutine
    end interface
end module
