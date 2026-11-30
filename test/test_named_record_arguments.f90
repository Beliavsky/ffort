! SPDX-License-Identifier: MIT
program test_named_record_arguments
    use, intrinsic :: iso_fortran_env, only: int64
    use fi_ir, only: program_t, diagnostic_t
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program
    implicit none
    character(*), parameter :: nl = new_line('a')
    character(*), parameter :: source = &
        'module labels'//nl// &
        'implicit none'//nl// &
        'type :: date_value'//nl// &
        'integer :: year,day=1'//nl// &
        'end type'//nl// &
        'type :: date_range'//nl// &
        'character(len=100) :: name'//nl// &
        'type(date_value) :: first,last'//nl// &
        'end type'//nl// &
        'contains'//nl// &
        'subroutine copy(xx,yy)'//nl// &
        'type(date_range), intent(in) :: xx(4:)'//nl// &
        'type(date_range), intent(out), allocatable :: yy(:)'//nl// &
        'if (allocated(yy)) error stop 1'//nl// &
        'if (xx(4)%first%day/=1.or.len(xx(4)%name)/=100) error stop 2'//nl// &
        'allocate(yy(size(xx)))'//nl// &
        'yy=xx'//nl// &
        'end subroutine'//nl// &
        'end module'//nl// &
        'program main'//nl// &
        'use labels'//nl// &
        'implicit none'//nl// &
        'type(date_range), allocatable :: input(:), output(:)'//nl// &
        'type(date_value), allocatable :: matrix(:,:)'//nl// &
        'allocate(matrix(-1:0,2:4))'//nl// &
        'matrix(0,4)%year=17'//nl// &
        'if (matrix(0,4)%year/=17) error stop 8'//nl// &
        'allocate(input(-2:-1),output(8:10))'//nl// &
        'input(-2)%name="X Z"'//nl// &
        'input(-2)%first%year=2026'//nl// &
        'input(-1)%last%year=2029'//nl// &
        'call copy(input,output)'//nl// &
        'if (.not.allocated(output)) error stop 3'//nl// &
        'if (lbound(output,1)/=1.or.ubound(output,1)/=2) error stop 4'//nl// &
        'if (len_trim(output(1)%name)/=3.or.output(1)%first%year/=2026) error stop 5'//nl// &
        'if (output(2)%last%year/=2029.or.output(2)%last%day/=1) error stop 6'//nl// &
        'output(2)%last%year=2030'//nl// &
        'if (input(-1)%last%year/=2029) error stop 7'//nl
    type(program_t) :: prog
    type(diagnostic_t) :: diag
    call check_and_run('', 0)
    call check_and_run('print *, output(2)%name'//nl, 2)
    call check_and_run('print *, output(2)%first%year'//nl, 2)
    print '(a)', 'PASS: fixed character and nested leaf values, default flags, and independent copyback'
contains
    subroutine check_and_run(statements, code)
        character(*), intent(in) :: statements
        integer, intent(in) :: code
        character(:), allocatable :: full_source
        full_source = source//statements//'end program'
        call parse_subset(full_source, prog, diag)
        call expect(0, 'parse named record argument')
        call verify_frontend(full_source, prog, diag)
        call expect(0, 'check named record argument')
        call execute_program(prog, diag, max_steps=100000_int64)
        call expect(code, 'execute named record argument')
    end subroutine check_and_run

    subroutine expect(code, label)
        integer, intent(in) :: code
        character(*), intent(in) :: label
        if (diag%code == code) return
        print '(a)', label
        if (allocated(diag%message)) print '(a)', diag%message
        error stop 1
    end subroutine expect
end program test_named_record_arguments
