! SPDX-License-Identifier: MIT
program test_mixed_record_inout_runtime
    use, intrinsic :: iso_fortran_env, only: int64,error_unit
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_runtime, only: execute_program
    implicit none
    character(*),parameter::nl=new_line('a')
    character(*),parameter::source='module m'//nl//'implicit none'//nl// &
        'type row'//nl//'integer::code=1, spare'//nl//'character(4)::name="old"'//nl// &
        'character(0)::zero=""'//nl//'real(8)::x=7.0_8'//nl//'end type'//nl//'contains'//nl// &
        'recursive subroutine advance(rows,pass)'//nl//'type(row),intent(inout)::rows(-2:)'//nl// &
        'integer,intent(in)::pass'//nl//'type(row),allocatable::other(:)'//nl// &
        'if(size(rows)==0)return'//nl//'if(pass==1)then'//nl//'allocate(other(4:4))'//nl// &
        'call advance(other,2)'//nl//'if(other(4)%code/=6.or.other(4)%name/="next")error stop 1'//nl// &
        'if(rows(-2)%name/="old".or.rows(-1)%x/=7.0_8)error stop 2'//nl// &
        'call inspect(rows)'//nl//'end if'//nl//'rows(-2)%code=6'//nl//'rows(-2)%name="next-long"'//nl// &
        'end subroutine'//nl//'subroutine inspect(rows)'//nl//'type(row),intent(in)::rows(0:)'//nl// &
        'if(rows(0)%code/=1.or.len(rows(0)%name)/=4)error stop 3'//nl// &
        'end subroutine'//nl//'end module'//nl//'program p'//nl//'use m'//nl//'implicit none'//nl// &
        'type(row),allocatable::work(:)'//nl//'allocate(work(-4:-3))'//nl//'call advance(work,1)'//nl// &
        'if(work(-4)%code/=6.or.work(-4)%name/="next")error stop 4'//nl// &
        'if(work(-3)%name/="old".or.lbound(work,1)/=-4.or.len(work(-3)%zero)/=0)error stop 5'//nl// &
        'deallocate(work)'//nl//'allocate(work(2:1))'//nl//'call advance(work,2)'//nl//'end program'
    type(program_t)::p,bad
    type(diagnostic_t)::d
    type(value_t)::raw(2)
    integer::trial,j,entry,callee,dummy,actual,store,forward,fd
    trial=0;entry=0;store=0;forward=0
    call parse_subset(source,p,d)
    call require(d%code==0,'parse bounded writable mixed record fixture')
    call execute_program(p,d,max_steps=200000_int64)
    call require(d%code==0,'recursive activation isolation, readonly forwarding, copyback, empty and zero-width')
    do j=1,p%nc
        if(p%code(j)%op==op_call)then
            if(p%code(j)%scope==0.and.entry==0)entry=j
            if(p%procedures(p%code(j)%symbol)%name=='inspect')forward=j
        end if
        if(valid_mixed_record_inout_field_store(p,p%code(j)))store=j
    end do
    call require(min(entry,store,forward)>0,'find controlled IR roles')
    callee=p%code(entry)%symbol
    dummy=p%procedures(callee)%args(1);actual=p%code(entry)%items(1)
    fd=p%procedures(p%code(forward)%symbol)%args(1)
    do trial=1,9
        bad=p
        select case(trial)
        case(1);bad%expressions(actual)%parenthesized=.true.
        case(2);bad%symbols(dummy)%is_target=.true.
        case(3);bad%symbols(dummy)%is_optional=.true.
        case(4);bad%symbols(dummy)%is_allocatable=.true.
        case(5);bad%code(store)%b=0
        case(6);bad%code(store)%component=99
        case(7);bad%expressions(actual)%rank=0
        case(8);bad%symbols(fd)%dummy_intent=3
        case(9);raw(1)=value_t(tag=bad%symbols(dummy)%typ)
        end select
        d=diagnostic_t()
        if(trial==9)then
            call execute_program(bad,d,procedure_index=callee,argument_values=raw)
        else
            call execute_program(bad,d,max_steps=200000_int64)
        end if
        call require(d%code==2,'reject invalid writable association, instruction or raw ingress')
        if(trial==9)call require(index(d%message,'validated private caller')>0,'direct native writable ingress rejected')
    end do
    print '(a)','PASS: recursive mixed vector value-result, flags, bounds, readonly forwarding and nine runtime guards'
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
