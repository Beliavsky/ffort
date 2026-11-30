! SPDX-License-Identifier: MIT
program type_bound_operator_metadata_guards
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    implicit none
    character, parameter :: nl = new_line('a')
    character(*), parameter :: src = &
        'module dates'//nl//'implicit none'//nl//'private'//nl//'public :: day'//nl// &
        'type :: day'//nl//'integer :: index'//nl//'contains'//nl// &
        'procedure, private :: shift'//nl//'generic :: operator(+) => shift'//nl//'end type'//nl// &
        'contains'//nl//'function shift(a,b) result(c)'//nl//'class(day), intent(in) :: a'//nl// &
        'integer, intent(in) :: b'//nl//'type(day) :: c'//nl//'c%index = a%index + b'//nl// &
        'end function'//nl//'end module'//nl//'program p'//nl//'use dates, only: day'//nl// &
        'implicit none'//nl//'type(day) :: a, b'//nl//'a%index = 2'//nl//'b = a + 3'//nl// &
        'print *, b%index'//nl//'end program'
    type(program_t) :: pr
    type(diagnostic_t) :: d
    integer :: i, root, owner
    call parse_subset(src, pr, d)
    if (d%code /= 0) error stop 'baseline failed to lower'
    call verify_frontend(src, pr, d)
    if (d%code /= 0) error stop 'baseline failed verification'
    root = 0
    do i=1,pr%ne
        if (pr%expressions(i)%kind/=ex_user_call) cycle
        if (pr%expressions(i)%bound_type<=0.or.pr%expressions(i)%op/='+') cycle
        root=i
    end do
    if (root==0) error stop 'missing operator'
    owner=pr%expressions(root)%bound_type
    if (.not. valid_type_operator_call(pr,pr%expressions(root),0)) error stop 'invalid baseline metadata'
    pr%derived_types(owner)%noperators=max_type_operators+1
    if (valid_type_operator_call(pr,pr%expressions(root),0)) error stop 'accepted excess metadata'
    pr%derived_types(owner)%noperators=1
    pr%derived_types(owner)%operators(1)%is_public=.false.
    if (valid_type_operator_call(pr,pr%expressions(root),0)) error stop 'accepted private operator outside module'
    pr%derived_types(owner)%operators(1)%is_public=.true.
    pr%derived_types(owner)%operators(1)%line=pr%derived_types(owner)%operators(1)%line+1
    call verify_frontend(src, pr, d)
    if (d%code == 0) error stop 'accepted forged operator source location'
    print '(a)', 'PASS: three type-bound operator metadata mutations'
end program type_bound_operator_metadata_guards
