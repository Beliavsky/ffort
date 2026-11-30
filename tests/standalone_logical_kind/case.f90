module representations
    implicit none
    integer, parameter :: lgt = kind(.true.)
end module

subroutine toggle(value,test)
    use representations
    implicit none
    integer, intent(in) :: value
    logical(lgt), intent(out) :: test
    test=value>0
end subroutine

program probe_logical_kind
    implicit none
    logical :: yes,no
    call toggle(6,yes)
    call toggle(-2,no)
    print '(l1,1x,l1)', yes,no
end program
