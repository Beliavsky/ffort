! SPDX-License-Identifier: MIT
program test_selected_dynamic_record_elements_guards
    use, intrinsic :: iso_fortran_env, only: int64
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program
    implicit none
    character(*),parameter::nl=new_line('a')
    character(*),parameter::source='module kinds'//nl//'implicit none'//nl// &
        'type::pair'//nl//'integer::a,b'//nl//'end type'//nl// &
        'contains'//nl//'subroutine show(x)'//nl//'type(pair),intent(in)::x(-1:)'//nl// &
        'integer::i'//nl//'character(24)::fmt'//nl//'i=-1'//nl// &
        'fmt="(a,2i0,a,2i0,a)"'//nl//'write (*,fmt) "L",x(i),"R",x(i+1),"!"'//nl// &
        'end subroutine'//nl//'end module'//nl//'program p'//nl//'use kinds'//nl//'implicit none'//nl// &
        'type(pair),allocatable::data(:)'//nl//'allocate(data(2))'//nl// &
        'data(1)%a=1'//nl//'data(1)%b=2'//nl//'data(2)%a=3'//nl//'data(2)%b=4'//nl// &
        'call show(data)'//nl//'end program'
    type(program_t)::good,bad
    type(diagnostic_t)::d
    integer::pc,r,q,k,j,t,s,x,checks
    pc=0;checks=0;j=0
    call parse_subset(source,good,d);call expect(d%code==0,'parse runtime format to literal standard output')
    call verify_frontend(source,good,d);call expect(d%code==0,'attest complete output and selector order')
    call execute_program(good,d,max_steps=500000_int64);call expect(d%code==0,'staging and rendering')
    do k=1,good%nc
        if(has_dynamic_formatted_record_items(good,good%code(k)))pc=k
    end do
    call expect(pc>0,'find dynamically formatted record output')
    r=good%code(pc)%items(2);q=good%code(pc)%items(4)
    t=good%expressions(r)%typ-ty_derived_base;s=good%expressions(r)%symbol;x=good%expressions(r)%left
    call expect(dynamic_formatted_record_width(good,good%code(pc),r)==2,'leaf width is two')
    do j=1,13
        bad=good
        select case(j)
        case(1);bad%code(pc)%a=x
        case(2);bad%code(pc)%advance_mode=1
        case(3);bad%symbols(s)%is_target=.true.
        case(4);bad%symbols(s)%is_optional=.true.
        case(5);bad%derived_types(t)%write_binding='forged'
        case(6);bad%expressions(r)%parenthesized=.true.
        case(7);bad%code(pc)%items(2)=q
        case(8);bad%expressions(x)%kind=ex_user_call
        case(9);bad%code(pc)%format_expr=x
        case(10);bad%symbols(good%expressions(good%code(pc)%format_expr)%symbol)%is_saved=.true.
        case(11);bad%code(pc)%symbol=s
        case(12);bad%expressions(r)%column=bad%expressions(r)%column+1
        case(13);bad%expressions(x)%column=bad%expressions(x)%column+1
        end select
        if(j<=11)call expect(.not.valid_record_output_items(bad,bad%code(pc)),'reject forged output coverage')
        d=diagnostic_t();call verify_frontend(source,bad,d)
        call expect(d%code/=0,'reject forged source/control metadata')
        if(j<=11)then
            d=diagnostic_t();call execute_program(bad,d,max_steps=500000_int64)
            call expect(d%code==2,'native runtime does not write through forged metadata')
        end if
    end do
    print '(a,i0)','PASS: selected dynamic record elements native guards: ',checks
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
