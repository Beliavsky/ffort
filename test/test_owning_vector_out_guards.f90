! SPDX-License-Identifier: MIT
program test_owning_vector_out_guards
    use, intrinsic :: iso_fortran_env, only: int64,error_unit
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program
    implicit none
    character(*),parameter::nl=new_line('a')
    character(*),parameter::source='module model'//nl//'implicit none'//nl// &
        'type row'//nl//'character(5)::tag'//nl//'real(8),allocatable::v(:)'//nl// &
        'logical,allocatable::keep(:)'//nl//'end type'//nl//'contains'//nl// &
        'subroutine init(rows)'//nl//'type(row),allocatable,intent(out)::rows(:)'//nl// &
        'integer::i,j'//nl//'i=1'//nl//'j=2'//nl//'allocate(rows(2))'//nl// &
        'rows(i)%tag="ok"'//nl//'end subroutine'//nl//'end module'//nl// &
        'program p'//nl//'use model,only:row,init'//nl//'implicit none'//nl// &
        'type(row),allocatable::a(:)'//nl//'type(row),allocatable::b(:)'//nl// &
        'call init(a)'//nl//'if(a(1)%tag/="ok")error stop 3'//nl//'end program'
    type(program_t)::p,bad
    type(diagnostic_t)::d
    type(value_t)::raw(1)
    integer::trial,k,entry,proc,dummy,actual,other,store,alternate
    trial=0;entry=0;store=0;other=0;alternate=0
    call parse_subset(source,p,d)
    call require(d%code==0,'parser')
    call verify_frontend(source,p,d)
    call require(d%code==0,'frontend')
    call execute_program(p,d,max_steps=20000_int64)
    call require(d%code==0,'runtime')
    do k=1,p%nc
        if(p%code(k)%op==op_call)entry=k
        if(valid_intrinsic_owning_writable_field_store(p,p%code(k)))store=k
    end do
    call require(min(entry,store)>0,'find exact instruction roles')
    proc=p%code(entry)%symbol;dummy=p%procedures(proc)%args(1);actual=p%code(entry)%items(1)
    do k=1,p%ns
        if(p%symbols(k)%scope==0.and.p%symbols(k)%name=='b')other=k
        if(p%symbols(k)%scope==proc.and.p%symbols(k)%name=='j')alternate=k
    end do
    call require(min(other,alternate)>0,'independent writable binding and bounded selector')
    do trial=1,7
        bad=p
        select case(trial)
        case(1);bad%expressions(actual)%symbol=other
        case(2);bad%expressions(actual)%column=bad%expressions(actual)%column+1
        case(3);bad%symbols(dummy)%dummy_intent=3
        case(4);bad%expressions(bad%code(store)%b)%symbol=alternate
        case(5);bad%expressions(actual)%parenthesized=.true.
        case(6);bad%symbols(dummy)%is_target=.true.
        case(7);raw(1)=value_t(tag=bad%symbols(dummy)%typ)
        end select
        d=diagnostic_t()
        if(trial<=4)then
            call verify_frontend(source,bad,d)
            call require(d%code/=0,'malformed binding/selector should fail independent source proof')
        else if(trial==7)then
            call execute_program(bad,d,procedure_index=proc,argument_values=raw)
            call require(d%code==2,'direct base ABI cannot start a private record OUT activation')
        else
            call execute_program(bad,d,max_steps=20000_int64)
            call require(d%code==2,'malformed call/dummy must fail before private staging')
        end if
    end do
    print '(a)','PASS: 4 independent source proof and 3 runtime ingress mutations'
contains
    subroutine require(check,message)
        logical,intent(in)::check
        character(*),intent(in)::message
        if(check)return
        write(error_unit,'(i0,2a)')trial,': ',message
        if(allocated(d%message))write(error_unit,'(a)')d%message
        stop 1
    end subroutine
end program
