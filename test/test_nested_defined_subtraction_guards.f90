! SPDX-License-Identifier: MIT
program test_nested_defined_subtraction_guards
    use, intrinsic :: iso_fortran_env, only: int64
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program
    implicit none
    character(*),parameter::nl=new_line('a')
    character(*),parameter::source='module mod_types'//nl//'implicit none'//nl// &
        'type::child'//nl//'integer::number=0'//nl//'end type'//nl// &
        'type::pair'//nl//'type(child)::date,time'//nl//'end type'//nl// &
        'interface operator(-)'//nl//'module procedure childdiff'//nl//'end interface'//nl// &
        'contains'//nl//'elemental integer function childdiff(a,b) result(n)'//nl// &
        'type(child),intent(in)::a,b'//nl//'n=a%number-b%number'//nl//'end function'//nl// &
        'elemental integer function pairdiff(a,b) result(n)'//nl// &
        'type(pair),intent(in)::a,b'//nl//'n=(a%time-b%time)+(a%date-b%date)'//nl//'end function'//nl// &
        'end module'//nl//'program p'//nl//'use mod_types'//nl//'implicit none'//nl// &
        'type(pair)::x,y'//nl//'x%time%number=12'//nl//'if(pairdiff(x,y)/=12) stop 1'//nl//'end program'
    type(program_t)::good,bad
    type(diagnostic_t)::d
    integer::root,a,b,j,k,f,o,checks
    root=0;checks=0;j=0;o=0
    call parse_subset(source,good,d)
    call expect(d%code==0,'parse scalar nested operator')
    call verify_frontend(source,good,d)
    call expect(d%code==0,'independent exact generic and operand source checks')
    call execute_program(good,d,max_steps=500000_int64)
    call expect(d%code==0,'detached runtime child snapshots')
    do k=1,good%ne
        if(valid_binary_nested_subtraction(good,k))root=k
    end do
    call expect(root>0,'find unique specific proof')
    f=good%expressions(root)%symbol;a=good%expressions(root)%args(1);b=good%expressions(root)%args(2)
    do k=1,good%no
        if(any(good%operators(k)%procedures==f))o=k
    end do
    call expect(o>0,'registered generic')
    do j=1,10
        bad=good
        select case(j)
        case(1);bad%expressions(root)%kind=ex_binary
        case(2);bad%expressions(root)%right=a
        case(3);bad%expressions(root)%args(2)=a
        case(4);bad%procedures(f)%is_pure=.false.
        case(5);bad%symbols(bad%procedures(f)%args(1))%dummy_intent=3
        case(6)
            k=bad%operators(o)%nprocedures+1
            bad%operators(o)%nprocedures=k;bad%operators(o)%procedures(k)=f
        case(7);bad%expressions(a)%rank=1
        case(8);bad%expressions(b)%parenthesized=.true.
        case(9);bad%expressions(a)%column=bad%expressions(a)%column+1
        case(10);bad%expressions(root)%column=bad%expressions(root)%column+1
        end select
        if(j<=8)call expect(.not.valid_binary_nested_subtraction(bad,root),'reject invalid, impure or ambiguous IR')
        d=diagnostic_t();call verify_frontend(source,bad,d)
        call expect(d%code/=0,'reject forged operator or child')
        if(j<=8)then
            d=diagnostic_t();call execute_program(bad,d,max_steps=500000_int64)
            call expect(d%code==2,'reject unsound IR at native runtime entry')
        end if
    end do
    print '(a,i0)','PASS: selected nested subtraction native guards: ',checks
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
