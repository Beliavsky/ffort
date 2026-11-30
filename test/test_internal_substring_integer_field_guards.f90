! SPDX-License-Identifier: MIT
program test_internal_substring_integer_field_guards
    use, intrinsic :: iso_fortran_env, only: int64
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program
    implicit none
    character(*),parameter::nl=new_line('a')
    character(*),parameter::source='module schemas'//nl//'implicit none'//nl// &
      'type :: rec'//nl//'integer::mo=31,yr=42'//nl//'end type'//nl//'end module'//nl// &
      'program test'//nl//'use schemas'//nl//'implicit none'//nl//'character(6)::txt'//nl// &
      'integer::lo,hi,ios,other'//nl//'type(rec)::r,s'//nl// &
      'txt="x24xyz";lo=2;hi=3;other=0'//nl// &
      'read(txt(lo:hi),*,iostat=ios)r%yr'//nl// &
      'if(ios/=0.or.r%yr/=24.or.r%mo/=31) error stop 1'//nl//'end program'
    type(program_t)::good,bad
    type(diagnostic_t)::d
    integer::j,p,component,base,slot,field,txt,lo,substitute,other,checks
    p=0;checks=0;j=0
    call parse_subset(source,good,d);call expect(d%code==0,'parse fixture')
    call verify_frontend(source,good,d);call expect(d%code==0,'bind fixture')
    call execute_program(good,d,max_steps=500000_int64);call expect(d%code==0,'execute fixture')
    do j=1,good%nc
        if(good%code(j)%op==op_read_internal)p=j
    end do
    other=0;substitute=0
    do j=1,good%ns
        if(good%symbols(j)%name=='other')other=j
        if(good%symbols(j)%name=='s')substitute=j
    end do
    call expect(min(p,other,substitute)>0,'find fixture anchors')
    component=good%code(p)%items(1);base=good%expressions(component)%left
    txt=good%code(p)%a;lo=good%expressions(txt)%left
    call expect(valid_internal_substring_integer_field(good,good%code(p),slot,field),'shared recognition')
    call expect(slot==good%expressions(base)%symbol.and.field==2,'actual owner separate from field ordinal')
    do j=1,14
        bad=good
        select case(j)
        case(1);bad%expressions(component)%symbol=17
        case(2);bad%expressions(component)%rank=1
        case(3);bad%expressions(component)%typ=ty_real
        case(4);bad%expressions(base)%kind=ex_element
        case(5);bad%code(p)%items=[component,component]
        case(6);bad%expressions(component)%left=0
        case(7);bad%expressions(lo)%symbol=good%expressions(good%code(p)%b)%symbol
        case(8);bad%expressions(component)%parenthesized=.true.
        case(9);bad%expressions(component)%lexical_block=1
        case(10);bad%expressions(component)%symbol=1
        case(11);bad%expressions(base)%symbol=substitute
        case(12);bad%expressions(good%code(p)%b)%symbol=other
        case(13);bad%expressions(component)%column=bad%expressions(component)%column+1
        case(14);bad%expressions(txt)%column=bad%expressions(txt)%column+1
        end select
        if(j<=9)then
            call expect(.not.valid_internal_read(bad,bad%code(p)),'reject malformed shared READ proof')
            d=diagnostic_t();call execute_program(bad,d,max_steps=500000_int64)
            call expect(d%code==2,'reject malformed runtime before store')
        end if
        d=diagnostic_t();call verify_frontend(source,bad,d)
        call expect(d%code/=0,'reject malformed or displaced READ source/target/IOSTAT')
    end do
    print '(a,i0)','PASS: internal substring INTEGER field guard checks: ',checks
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
