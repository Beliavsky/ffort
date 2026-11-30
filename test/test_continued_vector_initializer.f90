! SPDX-License-Identifier: MIT
program test_continued_vector_initializer
    use fi_ir, only: program_t, diagnostic_t, op_assign
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program
    implicit none
    character(*), parameter :: nl = new_line('a')
    character(*), parameter :: sample = 'program main'//nl// &
        'implicit none'//nl// &
        'integer, parameter :: dp=selected_real_kind(15)'//nl// &
        'real(dp) :: plain, &'//nl// &
        ' keep(3)=(/-1.0_dp,0.0_dp,1.0_dp/), marker=5.0_dp, other'//nl// &
        'if (any(keep/=[-1.0_dp,0.0_dp,1.0_dp]).or.marker/=5.0_dp) error stop 2'//nl// &
        'end program'//nl
    type(program_t) :: prog
    type(diagnostic_t) :: diag
    integer :: keep_pc,marker_pc,pc,i
    call parse_subset(sample,prog,diag)
    call expect_pass()
    keep_pc=0;marker_pc=0
    do i=1,prog%nc
        if(prog%code(i)%op/=op_assign)cycle
        select case(prog%symbols(prog%code(i)%symbol)%name)
        case('keep');keep_pc=i
        case('marker');marker_pc=i
        end select
    end do
    if(keep_pc==0.or.marker_pc==0) error stop 3
    call verify_frontend(sample,prog,diag)
    call expect_pass()
    call execute_program(prog,diag)
    call expect_pass()
    do pc=1,4
        call parse_subset(sample,prog,diag)
        call expect_pass()
        select case(pc)
        case(1);prog%code(keep_pc)%line=4
        case(2);prog%code(keep_pc)%column=prog%code(marker_pc)%column
        case(3);prog%code(keep_pc)%a=prog%code(marker_pc)%a
        case(4)
            i=prog%code(keep_pc)%symbol
            prog%symbols(i)%column=prog%code(marker_pc)%column
        end select
        call verify_frontend(sample,prog,diag)
        if(diag%code==0)then
            print '(a,i0)', 'Accepted wrong initializer occurrence ',pc
            error stop 4
        end if
    end do
    print '(a)', 'PASS: continued vector initializer values and four source-binding guards'
contains
    subroutine expect_pass()
        if(diag%code==0)return
        if(allocated(diag%message))print '(a)',diag%message
        error stop 1
    end subroutine expect_pass
end program test_continued_vector_initializer
