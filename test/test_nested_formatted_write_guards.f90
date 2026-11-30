! SPDX-License-Identifier: MIT
program test_nested_formatted_write_guards
    use, intrinsic :: iso_fortran_env, only: int64
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program
    implicit none
    character(*),parameter::nl=new_line('a')
    character(*),parameter::source='module types'//nl//'implicit none'//nl// &
        'type::child'//nl//'integer::first=2,second=3'//nl//'end type'//nl// &
        'type::parent'//nl//'character(6)::lbl="hi"'//nl//'type(child)::left,right'//nl//'end type'//nl// &
        'contains'//nl//'subroutine show(xx)'//nl//'type(parent),intent(in)::xx'//nl//'integer::iu_'//nl// &
        'iu_=6'//nl//'write(iu_,"(a,4(1x,i0))")trim(xx%lbl),xx%left,xx%right'//nl//'end subroutine'//nl// &
        'end module'//nl//'program p'//nl//'use types'//nl//'implicit none'//nl//'type(parent)::obj'//nl// &
        'obj%right%second=9'//nl//'call show(obj)'//nl//'end program'
    type(program_t)::good,bad
    type(diagnostic_t)::d
    integer::pc,r,q,t,j,k,checks
    pc=0;checks=0;j=0
    call parse_subset(source,good,d);call expect(d%code==0,'parse three source items')
    call verify_frontend(source,good,d);call expect(d%code==0,'verify exact UNIT, TRIM and fields')
    call execute_program(good,d,max_steps=500000_int64);call expect(d%code==0,'runtime stages both children')
    do k=1,good%nc
        if(valid_nested_formatted_write(good,good%code(k)))pc=k
    end do
    call expect(pc>0,'find static proof')
    r=good%code(pc)%items(2);q=good%code(pc)%items(3)
    t=good%expressions(r)%typ-ty_derived_base
    call expect(nested_formatted_record_width(good,good%code(pc),r)==2,'declaration order has two leaves')
    do j=1,9
        bad=good
        select case(j)
        case(1);bad%code(pc)%advance_mode=1
        case(2);bad%code(pc)%a=0
        case(3);bad%expressions(r)%rank=1
        case(4);bad%expressions(r)%left=0
        case(5);bad%code(pc)%items(3)=r
        case(6);bad%derived_types(t)%write_binding='claimed'
        case(7);bad%code(pc)%items(2:3)=[q,r]
        case(8);bad%expressions(r)%column=bad%expressions(r)%column+1
        case(9);bad%code(pc)%format='(a,dt,dt)'
        end select
        if(j<=6)call expect(.not.valid_nested_formatted_write(bad,bad%code(pc)), 'invalid shared subtype or controls')
        d=diagnostic_t();call verify_frontend(source,bad,d)
        call expect(d%code/=0,'independent exact WRITE source guard')
        if(j<=6.or.j==9)then
            d=diagnostic_t();call execute_program(bad,d,max_steps=500000_int64)
            call expect(d%code==2,'malformed native write rejected at runtime before output')
        end if
    end do
    print '(a,i0)','PASS: nested formatted WRITE guards: ',checks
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
