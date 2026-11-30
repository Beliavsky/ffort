! SPDX-License-Identifier: MIT
program test_main_host_vector_result_guard
    use fi_driver, only: compile_program
    use fi_frontend, only: verify_frontend
    use fi_ir, only: program_t, diagnostic_t, op_assign, op_print, valid_main_host_vector_result_assignment
    use fi_runtime, only: execute_program
    implicit none
    character(*), parameter :: nl = new_line('a')
    character(*), parameter :: source = &
        'module library'//nl// &
        'contains'//nl// &
        'function vec(src) result(dst)'//nl// &
        '  integer, intent(in) :: src(:)'//nl// &
        '  integer :: dst(size(src))'//nl// &
        '  dst=src+1'//nl// &
        'end function'//nl// &
        'end module'//nl// &
        'program main'//nl// &
        '  use library, only: vec'//nl// &
        '  integer :: a(2), b(2)'//nl// &
        '  a=[2,4]'//nl// &
        '  b=-5'//nl// &
        '  call commit()'//nl// &
        '  if (b(1) /= 3 .or. b(2) /= 5) error stop 1'//nl// &
        'contains'//nl// &
        '  subroutine commit()'//nl// &
        '    b=vec(a)'//nl// &
        '  end subroutine'//nl// &
        'end program'//nl
    type(program_t) :: p, bad
    type(diagnostic_t) :: diag
    integer :: i, pc, body_pc, e, a, f, s
    call compile_program(source,p,diag)
    if (diag%code /= 0) then
        print *,diag%message
        error stop 'valid host vector did not compile'
    end if
    pc=0
    do i=1,p%nc
        if (.not.valid_main_host_vector_result_assignment(p,p%code(i),check_effects=.true.)) cycle
        if (pc /= 0) error stop 'expected one proved assignment'
        pc=i
    end do
    if (pc == 0) error stop 'missing proved assignment'
    e=p%code(pc)%a
    s=p%code(pc)%symbol
    a=p%expressions(e)%args(1)
    f=p%expressions(e)%symbol
    body_pc=p%procedures(f)%first
    if (p%code(body_pc)%op /= op_assign) error stop 'unexpected vector body'
    call execute_program(p,diag)
    if (diag%code /= 0) then
        print *,diag%message
        error stop 'valid host vector did not execute'
    end if

    bad=p
    bad%expressions(a)%symbol=s
    call expect_rejection('destination aliases required IN actual')

    bad=p
    bad%expressions(e)%rank=0
    call expect_rejection('scalarized detached-result metadata')

    bad=p
    bad%code(body_pc)%op=op_print
    call expect_rejection('effectful opcode in reachable callee')

    bad=p
    bad%code(body_pc)%symbol=s
    call expect_rejection('reachable assignment escapes private lexical state')

    bad=p
    bad%code(pc)%b=a
    call expect_rejection('indexed write cannot borrow whole assignment authority')

    bad=p
    bad%symbols(s)%is_target=.true.
    call expect_rejection('TARGET metadata cannot borrow private authority')

    print '(a)','PASS: valid detached host-vector assignment and six malformed IR guards'
contains
    subroutine expect_rejection(label)
        character(*), intent(in) :: label
        if (valid_main_host_vector_result_assignment(bad,bad%code(pc),check_effects=.true.)) then
            print *,label
            error stop 'IR matcher admitted malformed host-vector assignment'
        end if
        diag=diagnostic_t()
        call verify_frontend(source,bad,diag)
        if (diag%code == 0) then
            print *,label
            error stop 'adapter admitted malformed host-vector assignment'
        end if
        diag=diagnostic_t()
        call execute_program(bad,diag)
        if (diag%code /= 2) then
            print *,label,diag%code
            error stop 'runtime admitted malformed host-vector assignment'
        end if
    end subroutine
end program
