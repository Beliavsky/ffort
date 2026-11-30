! SPDX-License-Identifier: MIT
program test_flat_component_copy_guards
    use, intrinsic :: iso_fortran_env, only: int64
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program
    implicit none
    character(*),parameter::nl=new_line('a')
    character(*),parameter::source='module types'//nl//'implicit none'//nl// &
      'type::stamp'//nl//'integer::year=11,day=3'//nl//'end type'//nl// &
      'type::wrapper'//nl//'type(stamp),allocatable::entries(:)'//nl//'end type'//nl// &
      'contains'//nl//'pure subroutine copy(aa,bb,rr)'//nl//'type(stamp),intent(in)::aa(:),bb(:)'//nl// &
      'type(wrapper),intent(out)::rr'//nl//'allocate(rr%entries(size(aa)))'//nl//'rr%entries=aa'//nl// &
      'end subroutine'//nl//'end module'//nl//'program p'//nl//'use types'//nl//'implicit none'//nl// &
      'type(stamp),allocatable::src(:),substitute(:)'//nl//'type(wrapper)::dst'//nl// &
      'allocate(src(-2:-1),substitute(-2:-1))'//nl//'src(-2)%year=2026'//nl// &
      'call copy(src,substitute,dst)'//nl//'if(dst%entries(1)%year/=2026)error stop 1'//nl//'end program'
    type(program_t)::good,bad
    type(diagnostic_t)::d
    integer::p,alt,j,k,checks
    p=0;alt=0;checks=0;j=0
    call parse_subset(source,good,d);call expect(d%code==0,'parse')
    call verify_frontend(source,good,d);call expect(d%code==0,'bind')
    call execute_program(good,d,max_steps=500000_int64);call expect(d%code==0,'execute')
    do k=1,good%nc
        if(valid_flat_component_copy(good,good%code(k)))p=k
    end do
    do k=1,good%ns
        if(good%symbols(k)%name=='bb')alt=k
    end do
    call expect(min(p,alt)>0,'find copy metadata and alternate input')
    do j=1,8
        bad=good
        associate(root=>bad%expressions(good%code(p)%a))
        select case(j)
        case(1);bad%code(p)%component=2
        case(2);root%rank=0
        case(3);root%parenthesized=.true.
        case(4);root%extent=2
        case(5);bad%code(p)%b=good%code(p)%a
        case(6);bad%code(p)%lexical_block=1
        case(7);root%symbol=alt
        case(8);root%column=root%column+1
        end select
        end associate
        if(j<=6)then
            call expect(.not.valid_flat_component_copy(bad,bad%code(p)),'reject malformed copy metadata')
            d=diagnostic_t();call execute_program(bad,d,max_steps=500000_int64)
            call expect(d%code==2,'runtime rejects before copied field visible')
        end if
        d=diagnostic_t();call verify_frontend(source,bad,d)
        call expect(d%code/=0,'reject malformed or false source')
    end do
    print '(a,i0)','PASS: flat record component copy guards: ',checks
contains
    subroutine expect(ok,label)
        logical,intent(in)::ok
        character(*),intent(in)::label
        if(ok)then
            checks=checks+1
            return
        end if
        print *,j,label
        if(allocated(d%message))print *,d%message
        error stop 1
    end subroutine
end program
