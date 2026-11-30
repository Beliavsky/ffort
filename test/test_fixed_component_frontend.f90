! SPDX-License-Identifier: MIT
program test_fixed_component_frontend
    use, intrinsic :: iso_fortran_env, only: error_unit, int64
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program
    implicit none

    character(*), parameter :: nl = new_line('a')
    character(*), parameter :: source = &
        'module fixed_mod' // nl // &
        'implicit none' // nl // &
        'integer, parameter :: lo=-2, hi=3' // nl // &
        'integer, parameter :: same_lo=-2, same_hi=3' // nl // &
        'type :: fixed_t' // nl // &
        'integer :: a(lo:hi)=17' // nl // &
        'integer :: b(same_lo:same_hi)=19' // nl // &
        'integer :: c(2)=23, d(-1:1)=29' // nl // &
        'end type' // nl // &
        'end module' // nl // &
        'program p' // nl // &
        'use fixed_mod' // nl // &
        'implicit none' // nl // &
        'type(fixed_t) :: q' // nl // &
        'if (size(q%a)/=6 .or. size(q%b)/=6) error stop 1' // nl // &
        'if (q%a(-2)/=17 .or. q%b(3)/=19) error stop 2' // nl // &
        'if (q%c(2)/=23 .or. q%d(-1)/=29) error stop 3' // nl // &
        'end program' // nl

    type(program_t) :: base, changed
    type(diagnostic_t) :: diag
    integer :: tests

    tests = 0
    call parse_subset(source, base, diag)
    call check(diag%code == 0, 'baseline parse')
    call verify_frontend(source, base, diag)
    call check(diag%code == 0, 'baseline producer/adapter attestation')
    call execute_program(base, diag)
    call check(diag%code == 0, 'baseline fixed components execute')
    call check(base%nt == 1 .and. base%derived_types(1)%ncomponents == 4, 'split grouped declarators')

    changed = base
    changed%derived_types(1)%component_lower(1) = -1_int64
    call rejects_frontend(changed, 'forged cached lower bound')
    call rejects_runtime(changed, 'forged cached lower bound')

    changed = base
    changed%derived_types(1)%component_upper(1) = 4_int64
    call rejects_frontend(changed, 'forged cached upper bound')
    call rejects_runtime(changed, 'forged cached upper bound')

    ! The substituted expression computes the same value but belongs to a
    ! different producer bound occurrence and a different parameter binding.
    changed = base
    changed%derived_types(1)%component_lower_expr(1) = base%derived_types(1)%component_lower_expr(2)
    call rejects_frontend(changed, 'equal-valued lower bound from another field')
    changed = base
    changed%derived_types(1)%component_upper_expr(1) = base%derived_types(1)%component_upper_expr(2)
    call rejects_frontend(changed, 'equal-valued upper bound from another field')

    changed = base
    changed%derived_types(1)%component_allocatable(1) = .true.
    call rejects_frontend(changed, 'fixed field marked allocatable with stale bounds')
    call rejects_runtime(changed, 'fixed field marked allocatable with stale bounds')

    changed = base
    changed%derived_types(1)%component_upper_expr(1) = 0
    call rejects_frontend(changed, 'missing fixed upper-bound expression')
    call rejects_runtime(changed, 'missing fixed upper-bound expression')

    write(error_unit, '(a,i0)') 'PASS: fixed component frontend/runtime provenance checks: ', tests
contains
    subroutine rejects_frontend(prog, label)
        type(program_t), intent(in) :: prog
        character(*), intent(in) :: label
        diag = diagnostic_t()
        call verify_frontend(source, prog, diag)
        call check(diag%code /= 0, 'frontend rejects ' // label)
    end subroutine

    subroutine rejects_runtime(prog, label)
        type(program_t), intent(in) :: prog
        character(*), intent(in) :: label
        diag = diagnostic_t()
        call execute_program(prog, diag)
        call check(diag%code /= 0, 'runtime rejects ' // label)
    end subroutine

    subroutine check(ok, label)
        logical, intent(in) :: ok
        character(*), intent(in) :: label
        tests = tests + 1
        if (ok) return
        write(error_unit, '(a)') 'FAIL: ' // label
        if (allocated(diag%message)) write(error_unit, '(a)') diag%message
        error stop 1
    end subroutine
end program test_fixed_component_frontend
