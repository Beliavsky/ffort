! SPDX-License-Identifier: MIT
program test_numeric_scatter_guards
    use, intrinsic :: iso_fortran_env, only: output_unit, error_unit
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program
    implicit none

    character(*), parameter :: nl = new_line('a')
    character(*), parameter :: source = &
        'program p' // nl // &
        'implicit none' // nl // &
        'integer :: a(4), i(2), j(2)' // nl // &
        'a = [10,20,30,40]' // nl // &
        'i = [1,3]' // nl // &
        'j = [2,4]' // nl // &
        'a(i) = a(j); a(j) = [70,90]' // nl // &
        'print "(4(I0,1X))", a' // nl // &
        'contains' // nl // &
        'integer function effect() result(r)' // nl // &
        'print "(A)", "EFFECT MUST NOT RUN"' // nl // &
        'r = 9' // nl // &
        'end function' // nl // &
        'end program' // nl

    type(program_t) :: base, mutated
    type(diagnostic_t) :: diag
    integer :: n, pc, later, marker, selector, rhs, dst, effect, k, ios
    character(128) :: line

    n = 0; pc = 0; later = 0; effect = 0
    call parse_subset(source, base, diag)
    call check(diag%code == 0, 'valid numeric source parses')
    call verify_frontend(source, base, diag)
    call check(diag%code == 0, 'two same-line scatters attest source')
    call reset_output()
    call execute_program(base, diag)
    call check(diag%code == 0, 'numeric source executes')
    rewind(output_unit)
    read(output_unit,'(a)',iostat=ios) line
    call check(ios == 0 .and. trim(line) == '20 70 40 90', 'correct positive stdout')

    do k = 1, base%nc
        if (.not.valid_numeric_scatter(base, base%code(k))) cycle
        if (pc == 0) then
            pc = k
        else
            later = k
        end if
    end do
    do k = 1, base%np
        if (base%procedures(k)%name == 'effect') effect = k
    end do
    call check(pc > 0 .and. later > pc .and. effect > 0, 'identified guard targets')
    marker = base%code(pc)%c
    selector = base%expressions(marker)%left
    dst = base%code(pc)%symbol
    rhs = base%code(pc)%a

    mutated = base
    mutated%expressions(marker)%symbol = base%expressions(selector)%symbol
    call deny_everywhere('marker points to another declaration')

    mutated = base
    mutated%expressions(marker)%rank = 2
    call deny_everywhere('marker rank')

    mutated = base
    mutated%expressions(selector)%real_kind = 16
    call deny_everywhere('selector kind')

    mutated = base
    mutated%symbols(dst)%is_pointer = .true.
    call deny_everywhere('pointer destination alias')

    mutated = base
    mutated%symbols(dst)%is_target = .true.
    call deny_everywhere('target destination alias')

    mutated = base
    mutated%symbols(dst)%is_associate = .true.
    call deny_everywhere('associate destination alias')

    mutated = base
    mutated%code(pc)%a = marker
    call deny_everywhere('write-only marker used as RHS')

    mutated = base
    mutated%expressions(rhs) = expr_t(kind=ex_user_call, symbol=effect, typ=ty_integer)
    allocate(mutated%expressions(rhs)%args(0))
    call deny_everywhere('effectful RHS rejected before its output')

    ! Two valid source scatters may not share a write-only association marker.
    mutated = base
    mutated%code(later)%c = marker
    call check(valid_numeric_scatter(mutated, mutated%code(later)), 'reused marker is locally well formed')
    diag = diagnostic_t()
    call verify_frontend(source, mutated, diag)
    call check(diag%code /= 0, 'adapter rejects shared scatter marker')

    mutated = base
    mutated%code(pc)%column = mutated%code(later)%column
    call check(valid_numeric_scatter(mutated, mutated%code(pc)), 'substituted source position is locally well formed')
    diag = diagnostic_t()
    call verify_frontend(source, mutated, diag)
    call check(diag%code /= 0, 'adapter rejects different same-line occurrence')

    write(error_unit,'(a,i0)') 'PASS: numeric scatter provenance and runtime guard checks: ', n
contains
    subroutine deny_everywhere(label)
        character(*), intent(in) :: label
        call check(.not.valid_numeric_scatter(mutated, mutated%code(pc)), 'classifier rejects ' // label)
        diag = diagnostic_t()
        call verify_frontend(source, mutated, diag)
        call check(diag%code /= 0, 'adapter rejects ' // label)
        diag = diagnostic_t()
        call reset_output()
        call execute_program(mutated, diag)
        call check(diag%code /= 0, 'runtime rejects ' // label)
        rewind(output_unit)
        read(output_unit,'(a)',iostat=ios) line
        call check(ios < 0, 'no output on ' // label)
    end subroutine
    subroutine reset_output()
        close(output_unit)
        open(unit=output_unit,status='scratch',action='readwrite',form='formatted')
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
end program test_numeric_scatter_guards
