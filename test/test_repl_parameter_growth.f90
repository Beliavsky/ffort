program test_repl_parameter_growth
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_runtime
    implicit none

    character(*), parameter :: nl = new_line('a')
    character(*), parameter :: head = 'program p'//nl//'integer :: k'//nl
    character(*), parameter :: initial = 'k=7'//nl
    character(*), parameter :: pending = 'k=k+2'//nl
    type(program_t) :: base, original, grown, bad
    type(scalar_session_t) :: session, trial
    type(diagnostic_t) :: diag
    type(value_t) :: value
    integer :: fault, frontier
    logical :: defined

    call parse(head//initial, base)
    call parse(head//initial//pending, original)
    call parse(head//'integer, parameter :: n = 2*5'//nl//initial//pending, grown)
    call execute_scalar_session(session, base, diag)
    call check(diag%code == 0, 'base execute')
    frontier = scalar_session_frontier(session)
    do fault = 1, 6
        trial = session
        call grow_scalar_session(trial, original, grown, 3, diag, fail_allocation_at=fault)
        call check(diag%code /= 0, 'staging failure')
        call rollback()
    end do

    ! A valid but different pending assignment is still not a growth transaction.
    bad = grown
    bad%code(2)%a = bad%code(1)%a
    trial = session
    call grow_scalar_session(trial, original, bad, 3, diag)
    call check(diag%code /= 0, 'shifted assignment forgery')
    call rollback()

    bad = grown
    bad%symbols(2)%constant_value%i = 99
    trial = session
    call grow_scalar_session(trial, original, bad, 3, diag)
    call check(diag%code /= 0, 'constant cache forgery')
    call rollback()

    trial = session
    call grow_scalar_session(trial, original, grown, 3, diag)
    call check(diag%code == 0, 'grow with pending instruction')
    call check(scalar_session_frontier(trial) == frontier, 'frontier unchanged')
    call inspect_scalar_session(trial, 1, value, defined, diag)
    call check(diag%code == 0 .and. defined .and. value%i == 7, 'no early pending assignment')
    call inspect_scalar_session(trial, 2, value, defined, diag)
    call check(diag%code == 0 .and. defined .and. value%i == 10, 'constant available immediately')
    call execute_scalar_session(trial, grown, diag)
    call execute_scalar_session(trial, grown, diag)
    call inspect_scalar_session(trial, 1, value, defined, diag)
    call check(diag%code == 0 .and. defined .and. value%i == 9, 'pending assignment runs once')

contains
    subroutine parse(source, prog)
        character(*), intent(in) :: source
        type(program_t), intent(out) :: prog
        call parse_subset(source//'end program p'//nl, prog, diag)
        call check(diag%code == 0, 'parse')
    end subroutine

    subroutine check(ok, label)
        logical, intent(in) :: ok
        character(*), intent(in) :: label
        if (ok) return
        print *, label
        if (allocated(diag%message)) print *, diag%message
        error stop 1
    end subroutine

    subroutine rollback()
        diag = diagnostic_t()
        call check(.not. scalar_session_tainted(trial), 'not tainted')
        call execute_scalar_session(trial, base, diag)
        call check(diag%code == 0 .and. scalar_session_frontier(trial) == frontier, 'snapshot unchanged')
        call inspect_scalar_session(trial, 1, value, defined, diag)
        call check(diag%code == 0 .and. defined .and. value%i == 7, 'state unchanged')
    end subroutine
end program
