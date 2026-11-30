! SPDX-License-Identifier: MIT
program test_record_matrix_output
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
        'subroutine copy(xx, yy, run_copy)'//nl// &
        'type(day_rec), intent(in) :: xx(4:,-3:)'//nl// &
        'type(day_rec), intent(out), allocatable :: yy(:,:)'//nl// &
        'logical, intent(in) :: run_copy'//nl// &
        'if (allocated(yy)) error stop 1'//nl// &
        'if (.not.run_copy) return'//nl// &
        'allocate(yy(-5:-4,7:9))'//nl// &
        'yy=xx'//nl// &
        'end subroutine'//nl// &
        'end module'//nl// &
        'program main'//nl// &
        'use dates'//nl// &
        'implicit none'//nl// &
        'type(day_rec), allocatable :: src(:,:), dest(:,:)'//nl// &
        'allocate(src(-2:-1,8:10),dest(2:3,4:6))'//nl// &
        'src(-2,8)%year=2026'//nl// &
        'src(-1,9)%year=2029'//nl// &
        'call copy(src,dest,.false.)'//nl// &
        'if (allocated(dest)) error stop 2'//nl// &
        'call copy(src,dest,.true.)'//nl// &
        'if (.not.allocated(dest)) error stop 3'//nl// &
        'if (lbound(dest,1)/=-5.or.lbound(dest,2)/=7) error stop 4'//nl// &
        'if (ubound(dest,1)/=-4.or.ubound(dest,2)/=9) error stop 5'//nl// &
        'if (dest(-5,7)%year/=2026.or.dest(-4,8)%year/=2029.or.dest(-5,9)%month/=6) error stop 6'//nl// &
        'dest(-4,8)%year=2070'//nl// &
        'if (lbound(src,1)/=-2.or.lbound(src,2)/=8.or.src(-1,9)%year/=2029) error stop 7'//nl
    type(program_t) :: prog
    type(diagnostic_t) :: diag
    call check_and_run('', 0)
    call check_and_run('print *, dest(-5,8)%year'//nl, 2)
    call check_and_run('print *, dest(-3,7)%month'//nl, 2)
    print '(a)', 'PASS: record matrix OUT reset, copy-back, independent axes and undefined fields'
contains
    subroutine check_and_run(statements, code)
        character(*), intent(in) :: statements
        integer, intent(in) :: code
        character(:), allocatable :: source
        source = source_prefix//statements//'end program'
        call parse_subset(source, prog, diag)
        call expect(0, 'parse record matrix output')
        call verify_frontend(source, prog, diag)
        call expect(0, 'check record matrix output')
        call execute_program(prog, diag, max_steps=100000_int64)
        call expect(code, 'execute record matrix output')
    end subroutine check_and_run

    subroutine expect(code, label)
        integer, intent(in) :: code
        character(*), intent(in) :: label
        if (diag%code == code) return
        print '(a)', label
        if (allocated(diag%message)) print '(a)', diag%message
        error stop 1
    end subroutine expect
end program test_record_matrix_output
