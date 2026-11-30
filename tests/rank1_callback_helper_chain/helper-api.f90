module helper_api
    implicit none
    interface erf
        function middle(x)
            real, intent(in) :: x(:)
            real :: middle(size(x))
        end function
    end interface
    interface leaf
        function shifted(x)
            real, intent(in) :: x(:)
            real :: shifted(size(x))
        end function
    end interface
end module
