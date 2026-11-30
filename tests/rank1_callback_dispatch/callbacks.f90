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
