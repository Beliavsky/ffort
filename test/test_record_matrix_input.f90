! SPDX-License-Identifier: MIT
program test_record_matrix_input
    use, intrinsic :: iso_fortran_env, only: int64
    use fi_ir, only: program_t, diagnostic_t
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program
    implicit none
    character(*), parameter :: nl = new_line('a')
    character(*), parameter :: source_prefix = &
        'module dates'//nl// &
        'implicit none'//nl// &
        'type :: day_rec'//nl// &
        'integer :: year,month=6'//nl// &
        'end type'//nl// &
        'contains'//nl// &
        'subroutine inspect(xx)'//nl// &
        'type(day_rec), intent(in) :: xx(:,:)'//nl
    character(*), parameter :: source_suffix = &
        'end subroutine'//nl// &
        'end module'//nl// &
        'program main'//nl// &
        'use dates'//nl// &
        'implicit none'//nl// &
        'type(day_rec), allocatable :: local(:,:)'//nl// &
        'allocate(local(-2:-1,8:10))'//nl// &
        'local(-2,8)%year=2026'//nl// &
        'local(-1,9)%year=2029'//nl// &
        'call inspect(local)'//nl// &
        'if (lbound(local,1)/=-2.or.lbound(local,2)/=8.or.local(-1,9)%year/=2029) error stop 4'//nl// &
        'end program'
    character(*), parameter :: body = &
        'if (size(xx)/=6.or.size(xx,1)/=2.or.size(xx,2)/=3) error stop 1'//nl// &
        'if (lbound(xx,1)/=1.or.ubound(xx,2)/=3) error stop 2'//nl// &
        'if (xx(1,1)%year/=2026.or.xx(2,2)%year/=2029.or.xx(1,3)%month/=6) error stop 3'//nl
    type(program_t) :: prog
    type(diagnostic_t) :: diag
    call check_and_run(body, 0)
    call check_and_run('print *, xx(3,1)%month'//nl, 2)
    call check_and_run('print *, xx(1,2)%year'//nl, 2)
    print '(a)', 'PASS: record matrix shape, caller bounds, cell order, axis bounds and undefined reads'
contains
    subroutine check_and_run(statements, code)
        character(*), intent(in) :: statements
        integer, intent(in) :: code
        character(:), allocatable :: source
        source = source_prefix//statements//source_suffix
        call parse_subset(source, prog, diag)
        call expect(0, 'parse readonly record matrix')
        call verify_frontend(source, prog, diag)
        call expect(0, 'check readonly record matrix')
        call execute_program(prog, diag, max_steps=100000_int64)
        call expect(code, 'execute readonly record matrix')
    end subroutine check_and_run

    subroutine expect(code, label)
        integer, intent(in) :: code
        character(*), intent(in) :: label
        if (diag%code == code) return
        print '(a)', label
        if (allocated(diag%message)) print '(a)', diag%message
        error stop 1
    end subroutine expect
end program test_record_matrix_input
