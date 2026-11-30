! SPDX-License-Identifier: MIT
program test_nested_int_generic_guards
    use, intrinsic :: iso_fortran_env, only: int64
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program
    implicit none
    character(*),parameter::nl=new_line('a')
    character(*),parameter::source='module m'//nl//'implicit none'//nl// &
        'type::part'//nl//'integer::n=2'//nl//'end type'//nl// &
        'type::stamp'//nl//'type(part)::date,time'//nl//'end type'//nl// &
        'interface int'//nl//'module procedure encode'//nl//'end interface'//nl//'contains'//nl// &
        'elemental function encode(x,seconds) result(r)'//nl// &
        'type(stamp),intent(in)::x'//nl//'logical,intent(in),optional::seconds'//nl// &
        'integer(8)::r'//nl//'r=100_8*x%date%n'//nl// &
        'if(.not.present(seconds)) r=r+x%time%n'//nl// &
        'end function'//nl//'elemental integer(8) function unary_plain(x) result(r)'//nl// &
        'integer,intent(in)::x'//nl//'r=x'//nl//'end function'//nl// &
        'end module'//nl//'program p'//nl//'use m'//nl//'implicit none'//nl// &
        'type(stamp)::x'//nl//'if(int(seconds=.false.,x=x)/=200_8) stop 1'//nl// &
        'if(unary_plain(2)/=2_8) stop 2'//nl//'end program'
    type(program_t)::good,bad
    type(diagnostic_t)::d
    integer::root,a,b,s,f,g,j,k,checks
    root=0;checks=0;j=0
    call parse_subset(source,good,d);call expect(d%code==0,'parse ordered generic with omitted/present standard form')
    call verify_frontend(source,good,d);call expect(d%code==0,'attest exact generic and reordered keyword positions')
    call execute_program(good,d,max_steps=500000_int64);call expect(d%code==0,'snapshot owner and execute integer8 result')
    do k=1,good%ne
        if(valid_nested_int_generic_call(good,k))root=k
    end do
    call expect(root>0,'find exact scalar generic proof')
    a=good%expressions(root)%args(1);b=good%expressions(root)%args(2);s=good%expressions(a)%symbol
    f=good%expressions(root)%symbol;g=good%expressions(root)%generic_id
    do j=1,10
        bad=good
        select case(j)
        case(1);bad%expressions(root)%generic_id=0
        case(2);bad%expressions(root)%args=[b,a]
        case(3);bad%expressions(root)%real_kind=4
        case(4);bad%expressions(a)%parenthesized=.true.
        case(5);bad%symbols(s)%is_target=.true.
        case(6);bad%symbols(bad%procedures(f)%args(2))%is_optional=.false.
        case(7);bad%generics(g)%procedures(1)=0
        case(8);bad%expressions(b)%rank=1
        case(9);bad%expressions(a)%column=bad%expressions(a)%column+1
        case(10);bad%expressions(b)%value%l=.true.
        end select
        if(j<=8)call expect(.not.valid_nested_int_generic_call(bad,root),'reject forged generic/type/actual metadata')
        d=diagnostic_t();call verify_frontend(source,bad,d)
        call expect(d%code/=0,'independent actual binding and values')
        if(j<=8)then
            d=diagnostic_t();call execute_program(bad,d,max_steps=500000_int64)
            call expect(d%code==2,'native execution refuses forged new call')
        end if
    end do
    print '(a,i0)','PASS: nested INT generic native guards: ',checks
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
