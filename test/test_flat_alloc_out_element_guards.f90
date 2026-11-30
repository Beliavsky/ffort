! SPDX-License-Identifier: MIT
program test_flat_alloc_out_element_guards
    use, intrinsic :: iso_fortran_env, only: int64
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program
    implicit none
    character(*),parameter::nl=new_line('a')
    character(*),parameter::source='module types'//nl//'implicit none'//nl// &
        'type::child'//nl//'integer::first,second=3'//nl//'end type'//nl// &
        'contains'//nl//'subroutine put(x,y,at)'//nl//'type(child),intent(in)::x'//nl// &
        'type(child),intent(out),allocatable::y(:)'//nl//'integer,intent(in)::at'//nl// &
        'allocate(y(-2:0))'//nl//'y(at)=x'//nl//'end subroutine'//nl// &
        'end module'//nl//'program p'//nl//'use types'//nl//'implicit none'//nl// &
        'type(child)::src'//nl//'type(child),allocatable::dst(:)'//nl// &
        'call put(src,dst,-1)'//nl//'if(dst(-1)%second/=3) stop 1'//nl//'end program'
    type(program_t)::good,bad
    type(diagnostic_t)::d
    integer::pc,r,b,s,j,k,checks
    pc=0;checks=0;j=0
    call parse_subset(source,good,d);call expect(d%code==0,'parse scalar dummy assignment')
    call verify_frontend(source,good,d);call expect(d%code==0,'verify selected target and scalar dummy')
    call execute_program(good,d,max_steps=500000_int64);call expect(d%code==0,'runtime copy with undefined first leaf')
    do k=1,good%nc
        if(valid_local_flat_record_element_assignment(good,good%code(k)))pc=k
    end do
    call expect(pc>0,'find shared proof')
    r=good%code(pc)%a;b=good%code(pc)%b;s=good%expressions(r)%symbol
    do j=1,9
        bad=good
        select case(j)
        case(1);bad%expressions(r)%parenthesized=.true.
        case(2);bad%symbols(s)%dummy_intent=3
        case(3);bad%symbols(s)%is_optional=.true.
        case(4);bad%symbols(bad%code(pc)%symbol)%is_target=.true.
        case(5);bad%expressions(b)%rank=1
        case(6);bad%expressions(b)%scope=0
        case(7);bad%expressions(r)%column=bad%expressions(r)%column+1
        case(8);bad%expressions(b)%kind=ex_user_call
        case(9);bad%expressions(b)%column=bad%expressions(b)%column+1
        end select
        if(j<=6.or.j==8) &
            call expect(.not.valid_local_flat_record_element_assignment(bad,bad%code(pc)), 'reject invalid metadata')
        d=diagnostic_t();call verify_frontend(source,bad,d)
        call expect(d%code/=0,'independent exact assignment occurrence guard')
        if(j<=6.or.j==8)then
            d=diagnostic_t();call execute_program(bad,d,max_steps=500000_int64)
            call expect(d%code==2,'malformed execution rejected')
        end if
    end do
    print '(a,i0)','PASS: flat allocatable OUT element assignment guards: ',checks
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
