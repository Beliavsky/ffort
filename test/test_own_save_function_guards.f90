! SPDX-License-Identifier: MIT
program test_own_save_function_guards
    use, intrinsic :: iso_fortran_env, only: error_unit
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program
    implicit none

    character(*), parameter :: nl = new_line('a')
    character(*), parameter :: source = &
        'module cells' // nl // &
        'implicit none' // nl // &
        'real :: foreign = 0.0' // nl // &
        'contains' // nl // &
        'integer function tick() result(r)' // nl // &
        'integer, save :: counter = 0' // nl // &
        'counter = counter + 1' // nl // &
        'r = counter' // nl // &
        'end function' // nl // &
        'real function noise() result(r)' // nl // &
        'real, save :: spare' // nl // &
        'real, save :: other' // nl // &
        'call random_number(spare)' // nl // &
        'r = spare' // nl // &
        'end function' // nl // &
        'real function bridge() result(r)' // nl // &
        'r = noise()' // nl // &
        'end function' // nl // &
        'end module' // nl // &
        'program p' // nl // &
        'use cells, only: tick, bridge' // nl // &
        'implicit none' // nl // &
        'integer :: a, b' // nl // &
        'real :: x' // nl // &
        'a = tick()' // nl // &
        'b = tick()' // nl // &
        'x = bridge()' // nl // &
        'if (a /= 1 .or. b /= 2) error stop 1' // nl // &
        'if (x < 0.0 .or. x >= 1.0) error stop 2' // nl // &
        'end program' // nl

    type(program_t) :: base, mutant
    type(diagnostic_t) :: diag
    integer :: n, pc, rhs, owner, caller, alternate, foreign, index_saved, k, assign_pc

    n = 0
    call parse_subset(source, base, diag)
    call check(diag%code == 0, 'accepted source IR')
    call verify_frontend(source, base, diag)
    call check(diag%code == 0, 'accepted producer and adapter')
    call execute_program(base, diag)
    call check(diag%code == 0, 'persistent assignment and ordinary wrapper draw')

    pc = 0; caller = 0; alternate = 0; foreign = 0; index_saved = 0; assign_pc = 0
    do k = 1, base%ns
        select case(base%symbols(k)%name)
        case('other'); alternate = k
        case('foreign'); foreign = k
        case('counter'); index_saved = k
        end select
    end do
    do k = 1, base%nc
        if (base%code(k)%op == op_random_number) pc = k
        if (base%code(k)%op == op_assign .and. base%code(k)%symbol == index_saved) assign_pc = k
    end do
    do k = 1, base%np
        if (base%procedures(k)%name == 'bridge') caller = k
    end do
    call check(pc > 0 .and. caller > 0 .and. alternate > 0 .and. foreign > 0 .and. assign_pc > 0, &
               'identified instruction paths and symbols')
    owner = base%code(pc)%scope; rhs = base%code(pc)%a
    call check(valid_function_own_saved_write(base, base%code(pc), owner), 'original RAND classification')
    call check(valid_function_own_saved_write(base, base%code(assign_pc), base%code(assign_pc)%scope), &
               'original assignment classification')

    mutant = base
    mutant%expressions(rhs)%parenthesized = .true.
    call deny_rand('parenthesized RAND operand')

    mutant = base
    mutant%code(pc)%symbol = foreign
    mutant%expressions(rhs)%symbol = foreign
    call deny_rand('foreign same-type storage')

    mutant = base
    mutant%procedures(owner)%is_recursive = .true.
    call deny_rand('recursive effect owner')

    mutant = base
    mutant%procedures(owner)%is_pure = .true.
    call deny_rand('pure effect owner')

    mutant = base
    mutant%code(pc)%target = pc
    call deny_rand('unrelated instruction control target')

    ! Another owned REAL SAVE cell may be a valid target in some source;
    ! reusing it here must still fail the independent source binding.
    mutant = base
    mutant%code(pc)%symbol = alternate
    mutant%expressions(rhs)%symbol = alternate
    call check(valid_function_own_saved_write(mutant, mutant%code(pc), owner), 'other owned cell is eligible')
    diag = diagnostic_t()
    call verify_frontend(source, mutant, diag)
    call check(diag%code /= 0, 'other owned cell does not match source')

    mutant = base
    mutant%procedures(caller)%is_recursive = .true.
    call check(valid_function_own_saved_write(mutant, mutant%code(pc), owner), 'classifier is local to owner')
    diag = diagnostic_t()
    call execute_program(mutant, diag)
    call check(diag%code == 2, 'recursive ancestor independently denied')

    write(error_unit,'(a,i0)') 'PASS: own SAVE function guard checks: ', n
contains
    subroutine deny_rand(label)
        character(*), intent(in) :: label
        call check(.not.valid_function_own_saved_write(mutant, mutant%code(pc), owner), &
                   'classifier rejects ' // label)
        diag = diagnostic_t()
        call verify_frontend(source, mutant, diag)
        call check(diag%code /= 0, 'adapter rejects ' // label)
        diag = diagnostic_t()
        call execute_program(mutant, diag)
        call check(diag%code == 2, 'runtime rejects ' // label)
    end subroutine
    subroutine check(ok, label)
        logical, intent(in) :: ok
        character(*), intent(in) :: label
        n = n + 1
        if (ok) return
        write(error_unit,'(a)') 'FAIL: ' // label
        if (allocated(diag%message)) write(error_unit,'(a)') diag%message
        error stop 1
    end subroutine
end program test_own_save_function_guards
