! SPDX-License-Identifier: MIT
program test_owning_record_inout_runtime
    use, intrinsic :: iso_fortran_env, only: int64,error_unit
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_runtime, only: execute_program
    implicit none
    character(*),parameter::nl=new_line('a')
    character(*),parameter::source='module model'//nl//'implicit none'//nl// &
        'type row'//nl//'integer::code=1, spare'//nl//'real(8),allocatable::v(:)'//nl// &
        'character(6),allocatable::labels(:)'//nl//'end type'//nl//'contains'//nl// &
        'recursive subroutine advance(rows,pass)'//nl//'type(row),allocatable,intent(inout)::rows(:)'//nl// &
        'integer,intent(in)::pass'//nl//'type(row),allocatable::other(:)'//nl// &
        'if(pass==1)then'//nl//'if(.not.allocated(rows))error stop 1'//nl// &
        'allocate(other(4:4))'//nl//'other(4)%code=20'//nl//'call advance(other,2)'//nl// &
        'if(other(4)%code/=21)error stop 2'//nl// &
        'if(rows(-2)%v(0)/=3.0_8.or.rows(-2)%labels(-1)/="old")error stop 3'//nl// &
        'rows(-2)%code=rows(-2)%code+1'//nl//'else'//nl//'rows(4)%code=rows(4)%code+1'//nl// &
        'end if'//nl//'end subroutine'//nl// &
        'subroutine enlarge(rows,n)'//nl//'type(row),allocatable,intent(inout)::rows(:)'//nl// &
        'integer,intent(in)::n'//nl//'if(allocated(rows))deallocate(rows)'//nl// &
        'allocate(rows(2:n+1))'//nl//'end subroutine'//nl// &
        'end module'//nl//'program p'//nl//'use model'//nl//'implicit none'//nl// &
        'type(row),allocatable::work(:),sibling(:)'//nl//'type(row)::base'//nl// &
        'allocate(work(-2:-1),sibling(55))'//nl//'allocate(base%v(0:1),base%labels(-1:0))'//nl// &
        'base%v(0)=3.0_8'//nl//'base%labels(-1)="old"'//nl//'base%code=9'//nl//'work(-2)=base'//nl// &
        'call advance(work,1)'//nl//'if(work(-2)%code/=10.or.work(-1)%code/=1)error stop 4'//nl// &
        'if(work(-2)%v(0)/=3.0_8.or.work(-2)%labels(-1)/="old")error stop 5'//nl// &
        'call enlarge(work,2)'//nl//'if(lbound(work,1)/=2.or.ubound(work,1)/=3)error stop 6'//nl// &
        'if(allocated(work(2)%v).or.work(2)%code/=1)error stop 7'//nl//'end program'
    type(program_t)::p,bad
    type(diagnostic_t)::d
    type(value_t)::raw(1)
    integer::trial,j,entry,callee,dummy,actual,store,grow,enlargement,newbound
    trial=0;entry=0;store=0;grow=0;enlargement=0
    call parse_subset(source,p,d)
    call require(d%code==0,'parse synthetic INOUT recursive lifecycle')
    call execute_program(p,d,max_steps=200000_int64)
    call require(d%code==0,'separate recursive backing, live flags, bounds and same-extent reallocation')
    do j=1,p%nc
        if(p%code(j)%op==op_call.and.p%code(j)%scope==0)then
            if(p%procedures(p%code(j)%symbol)%name=='advance')entry=j
            if(p%procedures(p%code(j)%symbol)%name=='enlarge')grow=j
        end if
        if(valid_intrinsic_owning_inout_field_store(p,p%code(j)))store=j
        if(p%code(j)%op==op_allocate.and.p%code(j)%scope>0)enlargement=j
    end do
    call require(min(entry,store,grow,enlargement)>0,'find exact source roles')
    callee=p%code(entry)%symbol;dummy=p%procedures(callee)%args(1);actual=p%code(entry)%items(1)
    newbound=p%code(grow)%items(2)
    do trial=1,10
        bad=p
        select case(trial)
        case(1);bad%expressions(actual)%parenthesized=.true.
        case(2);bad%symbols(dummy)%is_target=.true.
        case(3);bad%symbols(dummy)%is_optional=.true.
        case(4);bad%symbols(dummy)%dummy_intent=2
        case(5);bad%code(store)%b=0
        case(6);bad%code(store)%component=3
        case(7);bad%expressions(actual)%rank=0
        case(8);bad%expressions(newbound)%value%i=80_int64
        case(9);raw(1)=value_t(tag=bad%symbols(dummy)%typ)
        case(10);bad%expressions(actual)%scope=callee
        end select
        d=diagnostic_t()
        if(trial==9)then
            call execute_program(bad,d,procedure_index=callee,argument_values=raw)
        else
            call execute_program(bad,d,max_steps=200000_int64)
        end if
        call require(d%code==2,'malformed metadata or unpaid copyback rejected')
        if(trial==8)call require(index(d%message,'frame storage limit exceeded at copyout')>0,'caller pool rechecked')
        if(trial==9)call require(index(d%message,'validated private caller')>0,'direct ingress cannot supply writable loans')
    end do
    print '(a)','PASS: recursive private owning INOUT lifecycle, caller budget and ten runtime guards'
contains
    subroutine require(check,reason)
        logical,intent(in)::check
        character(*),intent(in)::reason
        if(check)return
        write(error_unit,'(i0,2a)')trial,': ',reason
        if(allocated(d%message))write(error_unit,'(a)')d%message
        stop 1
    end subroutine
end program
