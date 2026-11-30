! SPDX-License-Identifier: MIT
program test_flat_alloc_out_same_owner_guards
    use, intrinsic :: iso_fortran_env, only: int64
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program
    implicit none
    character(*),parameter::nl=new_line('a')
    character(*),parameter::source='module types'//nl//'implicit none'//nl// &
        'type::child'//nl//'integer::hour,minute=3'//nl//'end type'//nl// &
        'contains'//nl//'subroutine put(x,at)'//nl//'type(child),intent(out),allocatable::x(:)'//nl// &
        'integer,intent(in)::at'//nl//'allocate(x(-2:0))'//nl//'x(-2)%minute=19'//nl// &
        'x(at)=x(at-1)'//nl//'end subroutine'//nl//'end module'//nl// &
        'program p'//nl//'use types'//nl//'implicit none'//nl//'type(child),allocatable::dst(:)'//nl// &
        'call put(dst,-1)'//nl//'if(dst(-1)%minute/=19) stop 1'//nl//'end program'
    type(program_t)::good,bad
    type(diagnostic_t)::d
    integer::pc,r,ls,rs,j,k,checks
    pc=0;checks=0;j=0
    call parse_subset(source,good,d);call expect(d%code==0,'parse two scalar selectors')
    call verify_frontend(source,good,d);call expect(d%code==0,'independent source and binding checks')
    call execute_program(good,d,max_steps=500000_int64);call expect(d%code==0,'copy partial fields without reading undefined leaf')
    do k=1,good%nc
        if(valid_local_flat_record_element_assignment(good,good%code(k)))pc=k
    end do
    call expect(pc>0,'find shared proof')
    r=good%code(pc)%a;ls=good%code(pc)%b;rs=good%expressions(r)%left
    do j=1,9
        bad=good
        select case(j)
        case(1);bad%expressions(r)%parenthesized=.true.
        case(2);bad%expressions(r)%symbol=good%ns+1
        case(3);bad%expressions(r)%rank=1
        case(4);bad%expressions(r)%left=ls
        case(5);bad%expressions(r)%right=ls
        case(6);bad%expressions(rs)%kind=ex_user_call
        case(7);bad%expressions(rs)%scope=0
        case(8);bad%expressions(r)%column=bad%expressions(r)%column+1
        case(9);bad%expressions(rs)%column=bad%expressions(rs)%column+1
        end select
        if(j<=7) &
            call expect(.not.valid_local_flat_record_element_assignment(bad,bad%code(pc)), 'reject invalid IR')
        d=diagnostic_t();call verify_frontend(source,bad,d)
        call expect(d%code/=0,'independent exact occurrence guard')
        if(j<=7)then
            d=diagnostic_t();call execute_program(bad,d,max_steps=500000_int64)
            call expect(d%code==2,'malformed execution rejected')
        end if
    end do
    print '(a,i0)','PASS: same-owner flat record copy native guards: ',checks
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
