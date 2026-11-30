! SPDX-License-Identifier: MIT
program test_empty_stdin_guards
    use, intrinsic :: iso_fortran_env, only: error_unit
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program, standard_input_t
    implicit none
    character(*), parameter :: nl = new_line('a')
    character(*), parameter :: source = &
        'program p' // nl // &
        'implicit none' // nl // &
        'integer :: ios' // nl // &
        'character(10) :: line' // nl // &
        'read(*,*,iostat=ios)' // nl // &
        'if (ios /= 0) error stop 1' // nl // &
        "read(*,'(a)',iostat=ios) line" // nl // &
        "if (ios /= 0 .or. line /= 'second') error stop 2" // nl // &
        'end program' // nl
    type(program_t) :: base, altered
    type(diagnostic_t) :: diag
    type(standard_input_t) :: input
    integer :: k, first, second, n

    n = 0; first = 0; second = 0
    call parse_subset(source,base,diag)
    call check(diag%code == 0,'original source parses')
    call verify_frontend(source,base,diag)
    call check(diag%code == 0,'original source attests')
    do k=1,base%nc
        if(base%code(k)%op /= op_read_external) cycle
        if(allocated(base%code(k)%format))then
            second=k
        else
            first=k
        end if
    end do
    call check(first > 0 .and. second > first,'located empty and formatted reads')
    call bind()
    call execute_program(base,diag,standard_input=input)
    call check(diag%code == 0,'valid empty read succeeds')
    call check(input%position == len(input%data)+1,'empty read consumed exactly one record')

    altered = base
    altered%code(first)%items = base%code(second)%items
    call denied('nonempty list-directed stdin')
    altered = base
    altered%code(first)%format = '(a)'
    call denied('empty formatted stdin')
    altered = base
    altered%code(first)%format_expr = base%code(second)%items(1)
    call denied('dynamic format on empty stdin')
    altered = base
    altered%code(first)%err_expr = base%code(second)%items(1)
    call denied('ERR metadata on empty stdin')
    write(error_unit,'(a,i0)') 'PASS: empty stdin READ metadata and source checks: ',n
contains
    subroutine bind()
        diag = diagnostic_t()
        input = standard_input_t()
        input%data = "'unterminated text is discarded" // nl // 'second' // nl
    end subroutine
    subroutine denied(label)
        character(*), intent(in) :: label
        call check(.not.valid_external_read(altered,altered%code(first)), 'validator rejects ' // label)
        diag = diagnostic_t()
        call verify_frontend(source,altered,diag)
        call check(diag%code /= 0,'frontend rejects ' // label)
        call bind()
        call execute_program(altered,diag,standard_input=input)
        call check(diag%code /= 0,'runtime rejects ' // label)
        call check(input%position == 1,'invalid metadata did not consume input')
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
