module accumulator
    implicit none
    integer :: draws = 0
end module

module helper_api
    implicit none
    interface take
        subroutine take_real(value)
            real, intent(out) :: value
        end subroutine
    end interface
end module

program witness
    use accumulator, only: draws
    implicit none
    real :: answer, best
    best=10.0
    call relay(answer, best)
    print '(2f7.1,i4)', answer,best,draws
    call relay(answer, best)
    print '(2f7.1,i4)', answer,best,draws
end program

subroutine relay(answer,best)
    use helper_api, only: take
    implicit none
    real, intent(out) :: answer
    real, intent(inout) :: best
    call worker()
contains
    subroutine worker()
        real :: value
        value = trial(2.0)
        answer = value
    end subroutine
    real function trial(step)
        real, intent(in) :: step
        real :: draw
        call take(draw)
        best = best - draw
        trial = best + step
    end function
end subroutine

subroutine take_real(value)
    use accumulator, only: draws
    implicit none
    real, intent(out) :: value
    draws = draws + 1
    value = real(draws)
end subroutine
