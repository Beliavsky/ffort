module shared_state
    implicit none
    private
    public :: phase, current, last, ready, initialize
    integer :: phase = 0
    real :: current, last
    logical :: ready = .false.
    integer :: hidden = 0
    integer, target :: raw = 0
    integer :: array(2) = [1,2]
contains
    subroutine initialize()
        current = 3.5
        phase = 1
        ready = .true.
    end subroutine
end module

subroutine step(result)
    use shared_state, only: phase, current, last, ready, initialize
    implicit none
    real, intent(out) :: result
    if(phase==0) call initialize()
    if(.not.ready) error stop 1
    last = current
    result = last
    current = current + 2.0
end subroutine

subroutine read_previous(result)
    use shared_state, only: last
    implicit none
    real, intent(out) :: result
    result = last
end subroutine

program test_live_scalars
    implicit none
    real :: first, second, previous
    call step(first)
    call step(second)
    call read_previous(previous)
    print '(3f6.1)', first, second, previous
end program
