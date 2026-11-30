! SPDX-License-Identifier: MIT
program test_explicit_record_array_result
    use, intrinsic :: iso_fortran_env, only: int64
    use fi_ir, only: program_t, diagnostic_t
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program
    implicit none
    character(*), parameter :: nl = new_line('a')
    character(*), parameter :: source = &
        'module dates'//nl// &
        'implicit none'//nl// &
        'type :: month_year'//nl// &
        'integer :: month=1, year=0'//nl// &
        'end type'//nl// &
        'contains'//nl// &
        'function make_dates(text) result(xmy)'//nl// &
        'character(len=*), intent(in) :: text(:)'//nl// &
        'type(month_year) :: xmy(size(text))'//nl// &
        'integer :: i'//nl// &
        'do i=1,size(text)'//nl// &
        'xmy(i)%year=2020+len_trim(text(i))'//nl// &
        'end do'//nl// &
        'end function'//nl// &
        'end module'//nl// &
        'program main'//nl// &
        'use dates'//nl// &
        'implicit none'//nl// &
        'character(6) :: codes(2), empty(0)'//nl// &
        'type(month_year), allocatable :: rows(:)'//nl// &
        "codes(1)='one'"//nl// &
        "codes(2)='four'"//nl// &
        'allocate(rows(-2:-1))'//nl// &
        'rows=make_dates(codes)'//nl// &
        'if (size(rows)/=2.or.lbound(rows,1)/=-2) error stop 1'//nl// &
        'if (rows(-2)%year/=2023.or.rows(-1)%year/=2024.or.rows(-1)%month/=1) error stop 2'//nl// &
        'rows=make_dates(empty)'//nl// &
        'if (.not.allocated(rows).or.size(rows)/=0) error stop 3'//nl// &
        'rows=make_dates(codes)'//nl// &
        'if (lbound(rows,1)/=1.or.ubound(rows,1)/=2.or.rows(2)%year/=2024) error stop 4'//nl// &
        'end program'
    type(program_t) :: prog
    type(diagnostic_t) :: diag
    call parse_subset(source, prog, diag)
    call expect('parse explicit-shape record result')
    call verify_frontend(source, prog, diag)
    call expect('check explicit-shape record result')
    call execute_program(prog, diag, max_steps=100000_int64)
    call expect('execute calls with different runtime result shapes')
    print '(a)', 'PASS: explicit-shape record result, zero size, repeated calls, destination bounds and defaults'
contains
    subroutine expect(label)
        character(*), intent(in) :: label
        if (diag%code == 0) return
        print '(a)', label
        if (allocated(diag%message)) print '(a)', diag%message
        error stop 1
    end subroutine expect
end program test_explicit_record_array_result
