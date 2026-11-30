! SPDX-License-Identifier: MIT
program legacy_callback_metadata_guards
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    implicit none
    character, parameter :: nl = new_line('a')
    character(*), parameter :: src = &
        'program p'//nl//'implicit none'//nl//'external :: obj'//nl//'real(kind=8) :: y'//nl// &
        'call wrapper(obj,y)'//nl//'end program'//nl// &
        'subroutine wrapper(fx,y)'//nl//'implicit none'//nl//'external :: fx'//nl// &
        'real(kind=8), intent(out) :: y'//nl//'real(kind=8) :: x(2)'//nl// &
        'x = [2.0d0,3.0d0]'//nl//'call fx(2,x,y)'//nl//'end subroutine'//nl// &
        'subroutine obj(n,x,f)'//nl//'implicit none'//nl//'integer, intent(in) :: n'//nl// &
        'real(kind=8), intent(in) :: x(n)'//nl//'real(kind=8), intent(out) :: f'//nl// &
        'f = x(1) + x(2)'//nl//'end subroutine'
    type(program_t) :: pr
    type(diagnostic_t) :: diagnostic
    integer :: c, a, f, k, old
    call parse_subset(src, pr, diagnostic)
    if (diagnostic%code /= 0) error stop 'baseline cannot lower'
    call verify_frontend(src, pr, diagnostic)
    if (diagnostic%code /= 0) error stop 'baseline cannot verify'
    if (.not. valid_callback_graph(pr)) error stop 'baseline graph'
    a = 0; c = 0
    do k = 1, pr%nc
        if (pr%code(k)%op == op_call) a = k
        if (pr%code(k)%op == op_invoke_callback) c = k
    end do
    if (a == 0 .or. c == 0) error stop 'missing callback ops'
    f = pr%legacy_callback_externals(1)%procedure
    pr%legacy_callback_externals(1)%procedure = pr%code(a)%symbol
    if (valid_callback_graph(pr)) error stop 'accepted forged callback target'
    pr%legacy_callback_externals(1)%procedure = f
    old = pr%legacy_callback_externals(1)%line
    pr%legacy_callback_externals(1)%line = old + 1
    call verify_frontend(src, pr, diagnostic)
    if (diagnostic%code == 0) error stop 'accepted forged source declaration position'
    pr%legacy_callback_externals(1)%line = old
    k = pr%code(c)%items(2)
    pr%expressions(k)%parenthesized = .true.
    if (valid_callback_graph(pr)) error stop 'accepted grouped whole callback operand'
    pr%expressions(k)%parenthesized = .false.
    if (.not. valid_callback_graph(pr)) error stop 'baseline restore'
    print '(a)', 'PASS: three legacy callback metadata mutations'
end program legacy_callback_metadata_guards
