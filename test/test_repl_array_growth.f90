! SPDX-License-Identifier: MIT
program test_repl_array_growth
    use, intrinsic :: iso_fortran_env, only: int64
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_runtime
    implicit none

    character(*), parameter :: nl = new_line('a')
    character(*), parameter :: head = 'program p'//nl//'integer, parameter :: n=3'//nl// &
                                      'integer :: k, old(2)'//nl
    character(*), parameter :: initial = 'k=7'//nl//'old(1)=4'//nl
    character(*), parameter :: pending = 'k=k+2'//nl
    type(program_t) :: base, original, grown, bad
    type(scalar_session_t) :: session, trial
    type(diagnostic_t) :: diag
    type(value_t) :: value
    type(value_t), allocatable :: array(:)
    logical, allocatable :: flags(:)
    integer(int64) :: lower_index
    integer :: fault, frontier
    logical :: defined

    call parse(head//initial, base)
    call parse(head//initial//pending, original)
    call parse(head//'real :: x(0:n)'//nl//initial//pending, grown)
    call execute_scalar_session(session, base, diag)
    call check(diag%code == 0, 'base execute')
    frontier = scalar_session_frontier(session)
    do fault = 1, 8
        trial = session
        call grow_scalar_session(trial, original, grown, 4, diag, fail_allocation_at=fault)
        call check(diag%code /= 0, 'staging fault rejected')
        call rollback()
    end do
    bad = grown
    bad%symbols(4)%upper_bound = 4
    trial = session
    call grow_scalar_session(trial, original, bad, 4, diag)
    call check(diag%code /= 0, 'forged cached bound rejected')
    call rollback()
    bad = grown
    bad%symbols(4)%upper_expr = 1 ! Same numerical value, but not part of inserted declaration.
    trial = session
    call grow_scalar_session(trial, original, bad, 4, diag)
    call check(diag%code /= 0, 'bound borrowed from old declaration rejected')
    call rollback()

    trial = session
    call grow_scalar_session(trial, original, grown, 4, diag)
    call check(diag%code == 0 .and. scalar_session_frontier(trial) == frontier, 'no-execution growth')
    call inspect_session_array(trial, 4, array, flags, lower_index, diag)
    call check(diag%code == 0 .and. lower_index == 0, 'fresh array lower bound')
    call check(size(array) == 4 .and. .not. any(flags), 'fresh array undefined')
    call check_old()
    call inspect_scalar_session(trial, 2, value, defined, diag)
    call check(diag%code == 0 .and. defined .and. value%i == 7, 'pending unchanged during growth')
    call execute_scalar_session(trial, grown, diag)
    call execute_scalar_session(trial, grown, diag)
    call inspect_scalar_session(trial, 2, value, defined, diag)
    call check(diag%code == 0 .and. defined .and. value%i == 9, 'pending suffix runs only once')
    call check_old()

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

    subroutine check_old()
        call inspect_session_array(trial, 3, array, flags, lower_index, diag)
        call check(diag%code == 0 .and. lower_index == 1, 'old lower bound preserved')
        call check(size(array) == 2 .and. flags(1) .and. .not. flags(2), 'old partial state preserved')
        call check(array(1)%i == 4, 'old value preserved')
    end subroutine

    subroutine rollback()
        diag = diagnostic_t()
        call check(.not. scalar_session_tainted(trial), 'not tainted')
        call execute_scalar_session(trial, base, diag)
        call check(diag%code == 0 .and. scalar_session_frontier(trial) == frontier, 'snapshot unchanged')
        call inspect_scalar_session(trial, 2, value, defined, diag)
        call check(diag%code == 0 .and. defined .and. value%i == 7, 'scalar unchanged')
        call check_old()
    end subroutine
end program
