subroutine host(callback)
    implicit none
    interface
        function callback(point, weight)
            implicit none
            real, intent(in) :: point(:)
            real, intent(in) :: weight
            real :: callback
        end function
    end interface
end subroutine
program witness
    implicit none
    print '(i2)', 7
end program
