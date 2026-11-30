! SPDX-License-Identifier: MIT
program test_disabled_system_guards
    use, intrinsic :: iso_fortran_env, only: error_unit
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program
    implicit none
    character(*), parameter :: nl = new_line('a')
    character(*), parameter :: source = &
        'program p' // nl // &
        'implicit none' // nl // &
        'character(12) :: name' // nl // &
        'call system(name)' // nl // &
        'end program' // nl
    type(program_t) :: base, altered
    type(diagnostic_t) :: diag
    integer :: k, ins, n

    n = 0; ins = 0
    call parse_subset(source,base,diag)
    call check(diag%code == 0,'original source parses')
    call verify_frontend(source,base,diag)
    call check(diag%code == 0,'original source attests')
    do k = 1,base%nc
        if(base%code(k)%op == op_disabled_system) ins = k
    end do
    call check(ins > 0,'disabled marker present')
    call execute_program(base,diag)
    call check(diag%code /= 0,'runtime always stops at a valid marker')
    call check(allocated(diag%message),'runtime diagnostic exists')
    call check(index(diag%message,'CALL SYSTEM is disabled') > 0,'undefined operand was not evaluated')
    altered = base
    altered%code(ins)%a = altered%ne + 1
    call denied('out-of-range operand')
    altered = base
    altered%code(ins)%items = [base%code(ins)%a]
    call denied('extraneous operand list')
    altered = base
    altered%expressions(base%code(ins)%a)%real_kind = 8
    call denied('nondefault kind')
    altered = base
    altered%code(ins)%target = ins + 1
    call denied('unexpected continuation target')

    write(error_unit,'(a,i0)') 'PASS: disabled SYSTEM metadata and no-evaluation checks: ',n
contains
    subroutine denied(label)
        character(*), intent(in) :: label
        call check(.not.valid_disabled_system(altered,altered%code(ins)), 'validator rejects ' // label)
        diag = diagnostic_t()
        call verify_frontend(source,altered,diag)
        call check(diag%code /= 0,'frontend rejects ' // label)
        diag = diagnostic_t()
        call execute_program(altered,diag)
        call check(diag%code /= 0,'runtime rejects ' // label)
        call check(allocated(diag%message),'malformed validation diagnostic exists')
        call check(index(diag%message,'invalid disabled SYSTEM metadata') > 0,'malformed marker did not evaluate')
    end subroutine
    subroutine check(ok,label)
        logical, intent(in) :: ok
        character(*), intent(in) :: label
        n = n + 1
        if (ok) return
        write(error_unit,'(a)') 'FAIL: ' // label
        if (allocated(diag%message)) write(error_unit,'(a)') diag%message
        error stop 1
    end subroutine
end program
