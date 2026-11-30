module some_kinds
    implicit none
    private
    public :: lgt
    integer, parameter :: lgt = kind(.true.)
end module

module boolean_ops
    use some_kinds, only: lgt
    implicit none
contains
    subroutine fold(mask, both)
        logical(lgt), intent(in) :: mask(:)
        integer, parameter :: module_alias = lgt
        logical(kind=module_alias), intent(out) :: both
        both = all(mask)
    end subroutine
end module

program example
    use some_kinds, only: default_logical => lgt
    use boolean_ops, only: fold
    implicit none
    logical(kind=default_logical) :: values(2)
    logical(kind(.true.)) :: result1
    logical(4) :: result2
    values = [.true., .false.]
    call fold(values, result1)
    values(2) = .true.
    call fold(values, result2)
    print '(i0,2(1x,l1))', kind(result1), result1, result2
end program
