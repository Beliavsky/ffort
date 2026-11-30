! SPDX-License-Identifier: MIT
program test_static_record_write_guards
    use, intrinsic :: iso_fortran_env, only:error_unit, int64
    use fi_ir
    use fi_parser, only:parse_subset
    use fi_frontend, only:verify_frontend
    use fi_runtime, only:execute_program
    implicit none
    character(*),parameter :: nl=new_line('a')
    character(*),parameter :: text= &
        'module records'//nl//'implicit none'//nl//'type :: stat'//nl// &
        'real(8) :: r2, rmse'//nl//'end type'//nl//'end module'//nl// &
        'program p'//nl//'use records,only:stat'//nl//'implicit none'//nl// &
        'type(stat) :: summary, alternate'//nl//'integer :: heading'//nl//&
        'heading=21'//nl//'summary%r2=12.0_8'//nl//'summary%rmse=4.0_8'//nl// &
        'alternate=summary'//nl//'write (*,"(i0,2f8.2)") heading,summary'//nl//'end program'//nl
    type(program_t)::p,bad
    type(diagnostic_t)::diag
    integer::j,pc,root,s,t,k,trial

    trial=0
    call parse_subset(text,p,diag)
    call require(diag%code==0,'source parses')
    call verify_frontend(text,p,diag)
    call require(diag%code==0,'separate source proof agrees')
    pc=0;s=0
    do j=1,p%nc
        if(p%code(j)%op==op_print)pc=j
    end do
    do j=1,p%ns
        if(p%symbols(j)%name=='alternate')s=j
    end do
    call require(min(pc,s)>0,'found output and alternate record')
    root=p%code(pc)%items(2);k=p%code(pc)%items(1)
    t=p%expressions(root)%typ-ty_derived_base
    call require(static_formatted_record_width(p,p%code(pc),root)==2,'proved declaration-order width')
    call require(static_formatted_record_width(p,p%code(pc),-1)==0,'hostile invalid root safely rejected')

    trial=1
    bad=p;bad%expressions(root)%symbol=s
    call require(valid_record_output_items(bad,bad%code(pc)),'wrong lexical identity still structurally eligible')
    call verify_frontend(text,bad,diag)
    call require(diag%code/=0,'adapter independently refuses wrong lexical identity')

    trial=2
    bad=p;bad%code(pc)%format='(i0,2f9.2)'
    diag=diagnostic_t()
    call verify_frontend(text,bad,diag)
    call require(diag%code/=0,'adapter independently refuses wrong literal format')

    do trial=3,8
        bad=p
        select case(trial)
        case(3)
            bad%code(pc)%advance_mode=1
        case(4)
            bad%derived_types(t)%write_binding='fake'
        case(5)
            bad%code(pc)%items=[k,k,root]
        case(6)
            bad%code(pc)%format='(i0,dt)'
        case(7)
            bad%expressions(root)%parenthesized=.true.
        case(8)
            bad%derived_types(t)%component_ranks(2)=1
        end select
        diag=diagnostic_t()
        call execute_program(bad,diag,max_steps=10000_int64)
        call require(diag%code==2,'native static record transfer rejects invalid metadata')
    end do
    print '(a)','PASS: 8 source and native default formatted record transfer guards'
contains
    subroutine require(ok,what)
        logical,intent(in)::ok
        character(*),intent(in)::what
        if(ok)return
        write(error_unit,'(i0,2a)')trial,': ',what
        if(allocated(diag%message))write(error_unit,'(a)')diag%message
        error stop 1
    end subroutine
end program
