module kinds
    implicit none
    integer, parameter :: sp = kind(1.0)
end module

program witness
    implicit none
    interface
        function plus_sum(x)
            use kinds
            real(sp), intent(in), dimension(:) :: x
            real(sp), dimension(size(x)) :: plus_sum
        end function
    end interface
    interface
        function minus_sum(x)
            real, intent(in), dimension(:) :: x
            real, dimension(size(x)) :: minus_sum
        end function
    end interface
    print '(i2)', 42
end program
function plus_sum(x)
    implicit none
    real, intent(in), dimension(:) :: x
    real, dimension(size(x)) :: plus_sum
    plus_sum = x + sum(x)
end function

function minus_sum(x)
    implicit none
    real, intent(in), dimension(:) :: x
    real, dimension(size(x)) :: minus_sum
    minus_sum = x - sum(x)
end function
