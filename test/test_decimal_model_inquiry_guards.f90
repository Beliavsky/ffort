! SPDX-License-Identifier: MIT
program test_decimal_model_inquiry_guards
    use, intrinsic :: iso_fortran_env, only: int64,real64
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: evaluate_constant
    implicit none
    type(program_t)::p
    type(diagnostic_t)::d
    type(value_t)::v
    character(*),parameter::nl=new_line('a')
    character(9),parameter::ops(2)=[character(9)::'precision','range']
    character(:),allocatable::source,op
    integer::f,m,e,j,a,k,checks
    checks=0
    do f=1,2
        op=trim(ops(f))
        source='program p'//nl//'implicit none'//nl//'complex(8)::z'//nl// &
               'print *,kind('//op//'(x=z))'//nl//'end program'
        do m=0,15
            call parse_subset(source,p,d)
            call expect(d%code==0,'parse')
            e=0;k=0
            do j=1,p%ne
                if(p%expressions(j)%kind/=ex_call)cycle
                if(p%expressions(j)%op==op)e=j
                if(p%expressions(j)%op=='kind')k=j
            end do
            call expect(e>0.and.k>e,'find inquiries')
            a=p%expressions(e)%args(1)
            select case(m)
            case(1);p%expressions(e)%typ=ty_real
            case(2);p%expressions(e)%real_kind=8
            case(3);p%expressions(e)%rank=1
            case(4);p%expressions(e)%extent=1
            case(5);p%expressions(e)%dims=[1,0,0]
            case(6);p%expressions(e)%intrinsic_mask=1
            case(7);p%expressions(e)%args=[integer::]
            case(8);p%expressions(e)%args=[a,a]
            case(9);deallocate(p%expressions(e)%args)
            case(10);p%expressions(e)%args(1)=e
            case(11);p%expressions(a)%typ=ty_logical
            case(12);p%expressions(a)%real_kind=16
            case(13);p%expressions(a)%rank=4
            case(14);p%expressions(a)%kind=ex_element
            case(15);p%expressions(a)%symbol=0
            end select
            call verify_frontend(source,p,d);call expect((d%code==0).eqv.(m==0),'independent adapter proof')
            d=diagnostic_t()
            call evaluate_constant(p,e,v,d)
            call expect((d%code==0).eqv.(m==0),'published constant runtime')
            if(m==0)call expect(v%tag==ty_integer.and.v%real_kind==4.and. &
                v%i==int(merge(precision(0.0_real64),range(0.0_real64),f==1),int64),'model result')
            d=diagnostic_t()
            call evaluate_constant(p,k,v,d)
            call expect((d%code==0).eqv.(m==0),'outer KIND cannot bypass validation')
            if(m==0)call expect(v%i==4,'default INTEGER kind')
        end do
    end do
    print *, 'PASS: decimal model inquiry guard assertions:',checks
contains
    subroutine expect(ok,label)
        logical,intent(in)::ok
        character(*),intent(in)::label
        checks=checks+1
        if(ok)return
        print *,f,m,label
        if(allocated(d%message))print *,d%message
        error stop 'decimal model inquiry guard'
    end subroutine
end program

