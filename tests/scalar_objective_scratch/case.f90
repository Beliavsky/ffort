program witness
    implicit none
    interface
        function objective(point)
            implicit none
            real, intent(in) :: point(:)
            real :: objective
        end function
    end interface
    real :: p(2,3), y(2)
    integer :: i
    p = reshape([1.0, -1.0, 3.0, -2.0, 5.0, -6.0], [2,3])
    do i=1,2
        y(i) = objective(p(i,:))
    end do
    print '(2f8.2)', y
end program

function objective(point)
    implicit none
    real, intent(in) :: point(:)
    real :: objective
    real, parameter :: limit = 0.25, offset = 1.0
    real :: weights(size(point)), weighted(size(point)), rounded(size(point))
    real :: total, residue
    weights(1:3) = [1.0, 2.0, 3.0]
    weighted(:) = point(:) * weights(:)
    rounded(:) = nint(weighted(:))
    total = dot_product(weighted, weighted)
    weighted(:) = weighted(:) - rounded(:)
    residue = dot_product(weighted, weighted)
    objective = total + merge(2.0*residue, offset, residue > limit)
end function
