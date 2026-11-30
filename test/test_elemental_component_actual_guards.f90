! SPDX-License-Identifier: MIT
program test_elemental_component_actual_guards
    use, intrinsic :: iso_fortran_env, only: error_unit, int64
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program
    implicit none
    character(*),parameter::nl=new_line('a')
    character(*),parameter::source='module basket'//nl// &
        'type :: product'//nl// &
        'character(5),allocatable :: choice(:)'//nl// &
        'real(8),allocatable :: strike(:),extra(:)'//nl// &
        'end type'//nl//'contains'//nl// &
        'pure elemental function payoff(choice,level,strike) result(price)'//nl// &
        'character(*),intent(in)::choice'//nl// &
        'real(8),intent(in)::level,strike'//nl//'real(8)::price'//nl// &
        'price=merge(level-strike,strike-level,choice=="C")'//nl// &
        'end function'//nl//'end module'//nl// &
        'program p'//nl//'use basket,only:product,payoff'//nl//'implicit none'//nl// &
        'type(product)::book,other_book'//nl// &
        'real(8)::prices(1), values(1)'//nl//'integer::n'//nl// &
        'allocate(book%choice(-1:-1),book%strike(0:0))'//nl// &
        'book%choice(-1)="C"'//nl//'book%strike(0)=1.0_8'//nl// &
        'prices(1)=3.0_8'//nl//'n=1'//nl// &
        'values=payoff(book%choice,prices(n),book%strike)'//nl// &
        'if(values(1)/=2.0_8)error stop 8'//nl//'end program'
    type(program_t)::baseline,bad
    type(diagnostic_t)::d
    integer::j,i,e,flag,strike,level,owner,other,f,arg
    i=0
    call parse_subset(source,baseline,d)
    call expect(d%code==0,'valid source parser')
    call verify_frontend(source,baseline,d)
    call expect(d%code==0,'independent producer')
    e=0;other=0
    do j=1,baseline%ne
        if(valid_pure_elemental_component_call(baseline,j))e=j
    end do
    do j=1,baseline%ns
        if(baseline%symbols(j)%name=='other_book')other=j
    end do
    call expect(e>0.and.other>0,'exact lane and alternate owner')
    call execute_program(baseline,d)
    call expect(d%code==0,'runtime clean')
    flag=baseline%expressions(e)%args(1);strike=baseline%expressions(e)%args(3)
    level=baseline%expressions(e)%args(2);owner=baseline%expressions(flag)%left
    f=baseline%expressions(e)%symbol;arg=baseline%procedures(f)%args(1)
    do i=1,12
        bad=baseline
        select case(i)
        case(1);bad%expressions(flag)%parenthesized=.true.
        case(2);bad%expressions(flag)%character_len=12
        case(3);bad%expressions(strike)%real_kind=4
        case(4);bad%expressions(flag)%right=level
        case(5);bad%expressions(owner)%symbol=other
        case(6);bad%expressions(e)%extent=1_int64
        case(7);bad%symbols(arg)%dummy_intent=2
        case(8);bad%symbols(arg)%is_optional=.true.
        case(9);bad%procedures(f)%is_public=.false.
        case(10);bad%use_only(1)=.false.
        case(11);bad%expressions(level)%left=level
        case(12);bad%expressions(e)%generic_id=1
        end select
        call expect(.not.valid_pure_elemental_component_call(bad,e),'mutated semantic gate')
        d=diagnostic_t()
        call verify_frontend(source,bad,d)
        call expect(d%code/=0,'mutated adapter rejection')
        d=diagnostic_t()
        call execute_program(bad,d)
        call expect(d%code/=0,'mutated runtime rejection')
    end do
    bad=baseline
    bad%expressions(strike)%symbol=3
    call expect(valid_pure_elemental_component_call(bad,e),'alternate field structurally valid')
    d=diagnostic_t()
    call verify_frontend(source,bad,d)
    call expect(d%code/=0,'alternate component name rejected by source attestation')
    bad=baseline
    bad%expressions(flag)%column=bad%expressions(flag)%column+1
    call expect(valid_pure_elemental_component_call(bad,e),'alternate column structurally valid')
    d=diagnostic_t()
    call verify_frontend(source,bad,d)
    call expect(d%code/=0,'alternate component occurrence rejected by source attestation')
    print '(a)', 'PASS: 12 semantic/runtime and 2 independent component source mutations'
contains
    subroutine expect(ok,reason)
        logical,intent(in)::ok
        character(*),intent(in)::reason
        if(ok)return
        write(error_unit,'(a,i0,2a)')'case ',i,': ',reason
        if(allocated(d%message))write(error_unit,'(a)')d%message
        stop 1
    end subroutine
end program
