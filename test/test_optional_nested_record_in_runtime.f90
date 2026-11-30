! SPDX-License-Identifier: MIT
program test_optional_nested_record_in_runtime
    use, intrinsic :: iso_fortran_env, only: error_unit,int64
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_runtime, only: execute_program
    implicit none
    character(*),parameter::nl=new_line('a')
    character(*),parameter::source='module m'//nl//'implicit none'//nl// &
        'type day_t'//nl//'integer::year=1970,month'//nl//'end type'//nl// &
        'type stamp_t'//nl//'type(day_t)::date'//nl//'integer::flag=9'//nl//'end type'//nl//'contains'//nl// &
        'integer function score(arg) result(val)'//nl//'type(stamp_t),optional,intent(in)::arg'//nl// &
        'val=-1'//nl//'if(.not.present(arg))return'//nl//'val=arg%date%year'//nl//'end function'//nl// &
        'integer function forward(arg) result(val)'//nl//'type(stamp_t),optional,intent(in)::arg'//nl// &
        'val=score(arg)'//nl//'end function'//nl//'end module'//nl//'program p'//nl//'use m'//nl// &
        'implicit none'//nl//'type(stamp_t)::x,y'//nl//'x%date%year=2001'//nl//'y%date%year=2024'//nl// &
        'if(score()/=-1.or.forward()/=-1)error stop 1'//nl// &
        'if(score(x)/=2001.or.forward(y)/=2024.or.forward(x)/=2001)error stop 2'//nl// &
        'if(x%date%year/=2001.or.y%date%year/=2024)error stop 3'//nl//'end program'
    type(program_t)::p,bad
    type(diagnostic_t)::d
    type(value_t)::native(1)
    integer::trial,j,score,source_arg,present_arg,forward_arg,dummy,store,field
    trial=0;score=0;source_arg=0;present_arg=0;forward_arg=0;store=0
    call parse_subset(source,p,d)
    call prove(d%code==0,'parse optional nested fixture')
    call execute_program(p,d,max_steps=100000_int64)
    call prove(d%code==0,'read defined leaves while sibling remains undefined; omission/forward/snapshot')
    do j=1,p%np
        if(p%procedures(j)%name=='score')score=j
    end do
    call prove(score>0,'find score')
    dummy=p%procedures(score)%args(1)
    do j=1,p%ne
        associate(e=>p%expressions(j))
        if(e%kind==ex_call.and.e%op=='present')present_arg=e%args(1)
        if(e%kind/=ex_user_call.or.e%symbol/=score)cycle
        if(e%args(1)<1)cycle
        if(e%scope==0)source_arg=e%args(1)
        if(e%scope/=0)forward_arg=e%args(1)
        end associate
    end do
    do j=1,p%nc
        if(p%code(j)%scope/=score.or.p%code(j)%op/=op_assign)cycle
        if(p%code(j)%a<1)cycle
        if(valid_record_component_field(p,p%code(j)%a))store=j
    end do
    call prove(min(source_arg,present_arg,forward_arg,store)>0,'find source, PRESENT, forwarding and selected field roles')
    field=p%code(store)%a
    do trial=1,9
        bad=p
        select case(trial)
        case(1);bad%expressions(source_arg)%parenthesized=.true.
        case(2);bad%symbols(dummy)%is_target=.true.
        case(3);bad%symbols(dummy)%dummy_intent=3
        case(4);bad%expressions(present_arg)%rank=1
        case(5);bad%expressions(forward_arg)%real_kind=8
        case(6);bad%expressions(field)%symbol=2 ! month never defined
        case(7)
            bad%code(store)%op=op_assign_record_component_field
            bad%code(store)%symbol=dummy
            bad%code(store)%b=field
        case(8);native(1)=value_t(tag=bad%symbols(dummy)%typ)
        case(9);bad%expressions(source_arg)%scope=score
        end select
        d=diagnostic_t()
        if(trial==8)then
           call execute_program(bad,d,procedure_index=score,argument_values=native)
        else
           call execute_program(bad,d,max_steps=100000_int64)
        end if
        call prove(d%code==2,'reject wrong presence, lifetime, write, undefined leaf or metadata')
        if(trial==6)call prove(index(d%message,'undefined nested scalar record field')>0,'preserve undefined leaf')
        if(trial==8)call prove(index(d%message,'validated private caller binding')>0,'no raw native ingress')
    end do
    print '(a)','PASS: optional nested records, bounded forwarding, undefined sibling and nine runtime guards'
contains
    subroutine prove(ok,reason)
        logical,intent(in)::ok
        character(*),intent(in)::reason
        if(ok)return
        write(error_unit,'(i0,2a)')trial,': ',reason
        if(allocated(d%message))write(error_unit,'(a)')d%message
        stop 1
    end subroutine
end program
