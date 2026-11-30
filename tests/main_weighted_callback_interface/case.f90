program witness
    implicit none
    interface
        function score(point, weight)
            implicit none
            real, intent(in) :: point(:)
            real, intent(in) :: weight
            real :: score
        end function
    end interface
    print '(i2)', 7
end program

function score(point, weight)
    implicit none
    real, intent(in) :: point(:)
    real, intent(in) :: weight
    real :: score
    score = sum(point) * weight
end function
