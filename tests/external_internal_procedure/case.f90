module kinds
    implicit none
    integer, parameter :: working_kind=kind(1.0)
end module

subroutine outer(x,out)
    use kinds, only: working_kind
    implicit none
    real(working_kind), intent(in) :: x
    real(working_kind), intent(out) :: out
    real(working_kind) :: scale
    scale=4.0_working_kind
    out=inner(x)
contains
    function inner(y)
        implicit none
        real(working_kind), intent(in) :: y
        real(working_kind) :: inner
        inner=y*scale
    end function inner
end subroutine outer

program run_contained
    implicit none
    real :: result
    call outer(1.5,result)
    print '(f4.1)', result
end program
