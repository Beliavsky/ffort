function shifted(x)
    implicit none
    real, intent(in) :: x(:)
    real :: shifted(size(x))
    shifted = x + 2.0
end function

function middle(x)
    use helper_api, only: leaf
    implicit none
    real, intent(in) :: x(:)
    real :: middle(size(x))
    middle = leaf(x)
end function

function cdf(x)
    use helper_api
    implicit none
    real, intent(in) :: x(:)
    real :: cdf(size(x))
    cdf = 0.5*(1.0 + erf(x/sqrt(4.0)))
end function
