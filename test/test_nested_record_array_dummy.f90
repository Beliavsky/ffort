! SPDX-License-Identifier: MIT
program test_nested_record_array_dummy
    use, intrinsic :: iso_fortran_env, only: int64
    use fi_ir, only: program_t, diagnostic_t
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program
    implicit none
    character(*), parameter :: nl = new_line('a')
    character(*), parameter :: prefix = &
        'module dates'//nl// &
        'implicit none'//nl// &
        'type :: payload'//nl// &
        'integer :: year, month=6'//nl// &
        'end type'//nl// &
        'type :: stamp'//nl// &
        'type(payload) :: date, other'//nl// &
        'end type'//nl// &
        'contains'//nl// &
        'subroutine inspect(xx,skip)'//nl// &
        'type(stamp), intent(in) :: xx(4:)'//nl// &
        'logical, intent(in) :: skip'//nl
    character(*), parameter :: suffix = &
        'end subroutine'//nl// &
        'end module'//nl// &
        'program main'//nl// &
        'use dates'//nl// &
        'implicit none'//nl// &
        'type(stamp), allocatable :: dates_local(:)'//nl// &
        'integer :: j'//nl// &
        'allocate(dates_local(-2:0))'//nl// &
        'dates_local(-2)%date%year=2026'//nl// &
        'dates_local(0)%date%year=2030'//nl// &
        'do j=1,5'//nl// &
        'call inspect(dates_local,.true.)'//nl// &
        'call inspect(dates_local,.false.)'//nl// &
        'end do'//nl// &
        'if (lbound(dates_local,1)/=-2.or.dates_local(0)%date%year/=2030) error stop 4'//nl// &
        'end program'
    character(*), parameter :: body = &
        'if (skip) return'//nl// &
        'if (lbound(xx,1)/=4.or.ubound(xx,1)/=6) error stop 1'//nl// &
        'if (xx(4)%date%year/=2026.or.xx(6)%date%year/=2030) error stop 2'//nl// &
        'if (xx(5)%other%month/=6) error stop 3'//nl
    type(program_t) :: prog
    type(diagnostic_t) :: diag
    call parse_subset(prefix//body//suffix, prog, diag)
    call expect(diag%code == 0, 'parse nested readonly dummy')
    call verify_frontend(prefix//body//suffix, prog, diag)
    call expect(diag%code == 0, 'check nested readonly dummy')
    call execute_program(prog, diag, max_steps=100000_int64)
    call expect(diag%code == 0, 'repeated calls, rebased bounds, values and defaults')
    call parse_subset(prefix//'xx(4)%date%year=1'//nl//suffix, prog, diag)
    call expect(diag%code /= 0, 'reject WRITE to readonly nested leaf')
    diag = diagnostic_t()
    call parse_subset(prefix//'print *, xx(5)%date%year'//nl//suffix, prog, diag)
    call expect(diag%code == 0, 'parse undefined leaf read')
    call verify_frontend(prefix//'print *, xx(5)%date%year'//nl//suffix, prog, diag)
    call expect(diag%code == 0, 'check undefined leaf read')
    call execute_program(prog, diag, max_steps=100000_int64)
    call expect(diag%code == 2, 'undefined leaf stays undefined in copied argument')
    print '(a)', 'PASS: nested record dummy values, bounds, normal and early return, readonly and undefined leaf'
contains
    subroutine expect(ok, label)
        logical, intent(in) :: ok
        character(*), intent(in) :: label
        if (ok) return
        print '(a)', label
        if (allocated(diag%message)) print '(a)', diag%message
        error stop 1
    end subroutine expect
end program test_nested_record_array_dummy
