! SPDX-License-Identifier: MIT
program test_optional_owning_scalar_guards
    use, intrinsic :: iso_fortran_env, only: int64
    use fi_ir
    use fi_frontend, only: verify_frontend
    use fi_parser, only: parse_subset
    use fi_runtime, only: execute_program
    implicit none
    character(*),parameter::nl=new_line('a')
    character(*),parameter::source='module m'//nl//'implicit none'//nl//'type :: rec'//nl// &
      'integer,allocatable::bank(:)'//nl//'end type'//nl//'contains'//nl// &
      'subroutine check_payload(par)'//nl//'type(rec),intent(in),optional::par'//nl// &
      'if (.not.present(par))return'//nl//'if (.not.allocated(par%bank))error stop 1'//nl// &
      'if (par%bank(-2)/=71)error stop 2'//nl//'end subroutine'//nl// &
      'subroutine relay(arg)'//nl//'type(rec),intent(in),optional::arg'//nl// &
      'call check_payload(par=arg)'//nl//'end subroutine'//nl//'end module'//nl// &
      'program main'//nl//'use m'//nl//'implicit none'//nl//'type(rec)::first,other'//nl// &
      'allocate(first%bank(-2:-1))'//nl//'first%bank(-2)=71'//nl// &
      'call relay()'//nl//'call relay(arg=first)'//nl//'end program'
    type(program_t)::good,bad
    type(diagnostic_t)::d
    type(value_t)::forged(1)
    integer::trial,n,s,alt,outer,omitted,inner,root,relay,actual,present_root,component_root
    trial=0;n=0;outer=0;omitted=0;inner=0;alt=0;present_root=0;component_root=0
    call parse_subset(source,good,d);call expect(d%code==0,'parse')
    call verify_frontend(source,good,d);call expect(d%code==0,'verify')
    call execute_program(good,d,max_steps=500000_int64);call expect(d%code==0,'execute')
    do s=1,good%nc
        if(good%code(s)%op/=op_call)cycle
        if(good%code(s)%scope/=0)then
            inner=s
        else if(good%code(s)%items(1)==0)then
            omitted=s
        else
            outer=s
        end if
    end do
    do s=1,good%ns
        if(good%symbols(s)%name=='other')alt=s
    end do
    do s=1,good%ne
        associate(e=>good%expressions(s))
        if(e%kind==ex_call.and.e%op=='present')present_root=e%args(1)
        if(e%kind==ex_component.and.e%rank==1)component_root=s
        end associate
    end do
    call expect(min(alt,outer,inner,omitted,present_root,component_root)>0,'source anchors')
    root=good%code(inner)%items(1)
    relay=good%code(outer)%symbol
    actual=good%code(outer)%items(1)
    s=good%procedures(good%code(inner)%symbol)%args(1)
    call expect(valid_optional_owning_scalar_dummy(good,s),'optional descriptor proof')
    call expect(valid_optional_owning_scalar_actual(good,root,s,relay),'forwarded presence descriptor proof')
    call expect(valid_optional_owning_scalar_actual(good,0,s,0),'valid omission')
    do trial=1,8
        bad=good
        select case(trial)
        case(1);bad%expressions(actual)%parenthesized=.true.
        case(2);bad%expressions(root)%rank=1
        case(3);bad%expressions(present_root)%scope=0
        case(4);bad%symbols(s)%dummy_intent=3
        case(5);bad%expressions(component_root)%symbol=2
        case(6);bad%expressions(actual)%symbol=alt
        case(7);bad%expressions(actual)%column=bad%expressions(actual)%column+1
        case(8);bad%code(omitted)%items(1)=actual
        end select
        if(trial<=5)then
            d=diagnostic_t();call execute_program(bad,d,max_steps=500000_int64)
            call expect(d%code==2,'runtime rejects malformed descriptor before any body uses it')
        end if
        d=diagnostic_t();call verify_frontend(source,bad,d)
        call expect(d%code/=0,'producer rejects malformed or substituted source')
    end do
    forged(1)%tag=good%symbols(s)%typ
    d=diagnostic_t()
    call execute_program(good,d,procedure_index=good%code(inner)%symbol,argument_values=forged)
    call expect(d%code==2,'native arbitrary value may not bind optional owning slot')
    call expect(index(d%message,'validated private caller binding')>0,'native caller diagnostic')
    print '(a,i0)','PASS: optional owning scalar record verification assertions: ',n
contains
    subroutine expect(ok,label)
        logical,intent(in)::ok
        character(*),intent(in)::label
        if(ok)then
            n=n+1
            return
        end if
        print *,trial,label
        if(allocated(d%message))print *,d%message
        error stop 1
    end subroutine
end program
