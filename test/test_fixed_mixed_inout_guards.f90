! SPDX-License-Identifier: MIT
program test_fixed_mixed_inout_guards
    use fi_ir
    use fi_parser,only:parse_subset
    use fi_frontend,only:verify_frontend
    use fi_runtime,only:execute_program
    implicit none
    character(*),parameter::nl=new_line('a')
    character(*),parameter::src= &
        'module mixtures'//nl// &
        'implicit none'//nl// &
        'type :: row'//nl// &
        'character(5) :: label="items"'//nl// &
        'real(8) :: weight=1.0_8'//nl// &
        'end type'//nl// &
        'contains'//nl// &
        'subroutine edit(rows)'//nl// &
        'type(row),intent(inout)::rows(-1:)'//nl// &
        'if(size(rows)>0) rows(-1)%weight=2.0_8'//nl// &
        'end subroutine'//nl// &
        'subroutine work(n)'//nl// &
        'integer,intent(in)::n'//nl// &
        'type(row)::local(-2:0)'//nl// &
        'call edit(local)'//nl// &
        'end subroutine'//nl// &
        'end module'//nl// &
        'program demo'//nl// &
        'use mixtures, only: work'//nl// &
        'implicit none'//nl// &
        'call work(0)'//nl// &
        'end program'
    type(program_t) :: prog
    type(diagnostic_t) :: diag
    integer :: i,pc,a,d,s
    call parse_subset(src,prog,diag)
    if(diag%code/=0)then
        print *,diag%message
        error stop 'cannot parse fixed mixed call fixture'
    end if
    call verify_frontend(src,prog,diag)
    if(diag%code/=0)then
        print *,diag%message
        error stop 'cannot verify fixed mixed call fixture'
    end if
    pc=0
    do i=1,prog%nc
        if(prog%code(i)%op/=op_call)cycle
        if(prog%procedures(prog%code(i)%symbol)%name=='edit')pc=i
    end do
    if(pc<1)error stop 'fixed mixed call metadata missing'
    a=prog%code(pc)%items(1);d=prog%procedures(prog%code(pc)%symbol)%args(1);s=prog%expressions(a)%symbol
    if(.not.valid_mixed_record_inout_actual(prog,a,d,prog%code(pc)%scope))error stop 'valid fixed mixed actual rejected'
    prog%expressions(a)%extent=-1
    call rejected('forged unknown extent of fixed owner')
    prog%expressions(a)%extent=3
    prog%symbols(s)%is_saved=.true.
    call rejected('forged saved owner')
    prog%symbols(s)%is_saved=.false.
    prog%symbols(s)%is_target=.true.
    call rejected('forged TARGET owner')
    print '(a)','PASS: three fixed mixed record INOUT metadata guards'
contains
    subroutine rejected(what)
        character(*),intent(in)::what
        if(valid_mixed_record_inout_actual(prog,a,d,prog%code(pc)%scope))then
            print *,what
            error stop 'forged automatic owner passed the IR proof'
        end if
        diag=diagnostic_t()
        call execute_program(prog,diag)
        if(diag%code/=2)then
            print *,what
            error stop 'forged automatic owner was not rejected at runtime'
        end if
    end subroutine
end program
