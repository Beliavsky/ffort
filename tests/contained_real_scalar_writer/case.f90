program witness
    implicit none
    real :: answer, seen, best
    best = 100.0
    call relay(answer, seen, best)
    if (best /= 15.0) error stop 9
    print '(2f8.2)', answer, seen
end program

subroutine relay(answer, seen, best)
    implicit none
    real, intent(out) :: answer, seen
    real, intent(inout) :: best
    real :: scratch(3), p(2,3), y(2), old_score
    p = reshape([1.0,2.0,3.0,4.0,5.0,6.0], [2,3])
    scratch = 1.0
    y = 10.0
    old_score = 1.0
    call worker()
    if (old_score /= 15.0) error stop 10
    seen = sum(scratch) + sum(p(1,:)) + y(1)
contains
    subroutine worker()
        real :: local
        local = try_point(2.0)
        answer = local
    end subroutine
    real function try_point(coefficient)
        real, intent(in) :: coefficient
        real :: point(3)
        integer :: row
        row = 1
        point = scratch*coefficient + p(row,:)
        if (sum(point) < 20.0) then
            old_score = sum(point)
            best = old_score
            y(row) = best
            scratch(:) = scratch(:) - p(row,:) + point
            p(row,:) = point(:)
        end if
        try_point = sum(point)
    end function
end subroutine
