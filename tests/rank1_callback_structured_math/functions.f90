function shifted(x, workspace)
    implicit none
    real, intent(in) :: x(:)
    real, optional, intent(out) :: workspace(:)
    real :: shifted(size(x))
    real :: scratch(size(x))
    real, save :: shift = 2.0
    integer :: i
    scratch = x
    do i = 1, size(x)
        if (scratch(i) > 100.0) exit
        scratch(i) = scratch(i) + shift
    end do
    shifted = scratch
    if (present(workspace)) then
        workspace = scratch
    end if
end function

function middle(x)
    use helper_api, only: leaf
    use checks, only: require
    implicit none
    real, intent(in) :: x(:)
    real :: middle(size(x))
    call require(all(x < 100.0), 'out of range')
    middle = leaf(x)
    where (x > 50.0) middle = 0.0
end function

function cdf(x)
    use helper_api
    implicit none
    real, intent(in) :: x(:)
    real :: cdf(size(x))
    cdf = 0.5*(1.0 + erf(x/sqrt(4.0)))
end function
