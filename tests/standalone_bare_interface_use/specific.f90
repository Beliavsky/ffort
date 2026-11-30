function shifted_values(x)
    implicit none
    real, intent(in) :: x(:)
    real :: shifted_values(size(x))
    shifted_values=x+2.0
end function
