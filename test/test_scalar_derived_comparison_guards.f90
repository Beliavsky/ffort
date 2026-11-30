! SPDX-License-Identifier: MIT
program test_scalar_derived_comparison_guards
    use, intrinsic :: iso_fortran_env, only: int64
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program
    implicit none
    character(*),parameter::nl=new_line('a')
    character(*),parameter::source='module m'//nl//'implicit none'//nl// &
        'type::part'//nl//'integer::key,unused'//nl//'end type'//nl// &
        'interface operator(.ne.)'//nl//'module procedure different'//nl//'end interface'//nl//'contains'//nl// &
        'elemental logical function different(a,b) result(r)'//nl// &
        'type(part),intent(in)::a,b'//nl//'r=a%key/=b%key'//nl//'end function'//nl// &
        'subroutine prove(x,r)'//nl//'type(part),intent(in)::x(-1:,2:)'//nl//'logical,intent(out)::r'//nl// &
        'integer::i'//nl//'i=-1'//nl//'r=x(i,2) /= x(i+1,3)'//nl// &
        'end subroutine'//nl//'end module'//nl//'program p'//nl//'use m'//nl//'implicit none'//nl// &
        'type(part),allocatable::x(:,:)'//nl//'logical::r'//nl//'allocate(x(2,2))'//nl// &
        'x(1,1)%key=21'//nl//'x(2,2)%key=19'//nl//'call prove(x,r)'//nl//'if(.not.r) stop 1'//nl//'end program'
    type(program_t)::good,bad
    type(diagnostic_t)::d
    integer::root,l,r,s,f,o,j,k,checks
    root=0;checks=0;j=0;o=0
    call parse_subset(source,good,d);call expect(d%code==0,'parse readonly matrix relation')
    call verify_frontend(source,good,d);call expect(d%code==0,'bind alias and both coordinates independently')
    call execute_program(good,d,max_steps=500000_int64);call expect(d%code==0,'compare without reading unused undefined field')
    do k=1,good%ne
        if(valid_binary_matrix_comparison(good,k))root=k
    end do
    call expect(root>0,'find matrix proof')
    l=good%expressions(root)%args(1);r=good%expressions(root)%args(2)
    f=good%expressions(root)%symbol;s=good%expressions(l)%symbol
    do k=1,good%no
        if(any(good%operators(k)%procedures==f))o=k
    end do
    call expect(o>0,'find exact same-module specific in generic')
    do j=1,11
        bad=good
        select case(j)
        case(1);bad%expressions(root)%typ=ty_integer
        case(2);bad%expressions(root)%left=r
        case(3);bad%expressions(root)%args(2)=l
        case(4);bad%symbols(s)%is_target=.true.
        case(5);bad%procedures(f)%is_pure=.false.
        case(6);bad%symbols(bad%procedures(f)%args(2))%dummy_intent=3
        case(7)
            k=bad%operators(o)%nprocedures+1
            bad%operators(o)%nprocedures=k;bad%operators(o)%procedures(k)=f
        case(8);bad%expressions(l)%right=0
        case(9);bad%expressions(bad%expressions(l)%left)%kind=ex_user_call
        case(10);bad%expressions(r)%column=bad%expressions(r)%column+1
        case(11);bad%expressions(bad%expressions(r)%right)%column=bad%expressions(bad%expressions(r)%right)%column+1
        end select
        if(j<=9)call expect(.not.valid_binary_matrix_comparison(bad,root),'reject forged rank/selector/operator')
        d=diagnostic_t();call verify_frontend(source,bad,d)
        call expect(d%code/=0,'independent source rejects forged occurrence')
        if(j<=9)then
            d=diagnostic_t();call execute_program(bad,d,max_steps=500000_int64)
            call expect(d%code==2,'runtime rejects forged comparison')
        end if
    end do
    print '(a,i0)','PASS: selected scalar derived comparison native guards: ',checks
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
