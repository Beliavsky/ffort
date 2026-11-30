! SPDX-License-Identifier: MIT
program test_named_assumed_shape_out_guards
    use, intrinsic :: iso_fortran_env, only: int64
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program
    implicit none
    character(*),parameter::nl=new_line('a')
    character(*),parameter::source='module chronology'//nl//'implicit none'//nl// &
      'type :: day'//nl//'integer :: y=2000, m=9, uninit'//nl//'end type'//nl// &
      'type :: named'//nl//'character(8):: label="old"'//nl//'type(day):: first,last'//nl//'end type'//nl// &
      'contains'//nl//'subroutine fill(v)'//nl//'type(named),intent(out)::v(-1:)'//nl// &
      'v(-1)%label="box"'//nl//'v(-1)%first%y=1981'//nl//'end subroutine'//nl//'end module'//nl// &
      'program test'//nl//'use chronology'//nl//'implicit none'//nl// &
      'type(named),allocatable::a(:),b(:)'//nl//'allocate(a(4:5),b(-2:-1))'//nl// &
      'a(4)%first%m=12'//nl//'call fill(a)'//nl// &
      'if(lbound(a,1)/=4.or.ubound(a,1)/=5) error stop 1'//nl// &
      'if(a(4)%first%y/=1981.or.a(4)%first%m/=9.or.a(4)%label/="box") error stop 2'//nl// &
      'if(a(5)%label/="old".or.a(5)%first%y/=2000) error stop 3'//nl//'end program'
    type(program_t)::good,bad
    type(diagnostic_t)::d
    integer::j,k,actual,other,formal,root,callpc,checks
    checks=0;j=0;actual=0;other=0;formal=0;root=0;callpc=0
    call parse_subset(source,good,d);call expect(d%code==0,'parse')
    call verify_frontend(source,good,d);call expect(d%code==0,'bind')
    call execute_program(good,d,max_steps=500000_int64);call expect(d%code==0,'execute')
    do k=1,good%ns
        if(good%symbols(k)%name=='a')actual=k
        if(good%symbols(k)%name=='b')other=k
        if(good%symbols(k)%name=='v')formal=k
    end do
    do k=1,good%nc
        if(good%code(k)%op==op_call)callpc=k
    end do
    call expect(min(actual,other,formal,callpc)>0,'fixture anchors')
    root=good%code(callpc)%items(1)
    call expect(valid_required_named_record_out_dummy(good,formal),'named form')
    call expect(.not.valid_required_flat_record_out_dummy(good,formal),'old flat proof did not change')
    call expect(valid_required_plain_record_vector_out_actual(good,root,formal,0),'private allocatable actual')
    do j=1,6
        bad=good
        select case(j)
        case(1);bad%expressions(root)%parenthesized=.true.
        case(2);bad%expressions(root)%kind=ex_section
        case(3);bad%symbols(formal)%lower_bound=-2_int64
        case(4);bad%symbols(formal)%is_optional=.true.
        case(5);bad%symbols(formal)%dummy_intent=3
        case(6);bad%expressions(root)%symbol=other
        end select
        select case(j)
        case(1,2)
            call expect(.not.valid_required_plain_record_vector_out_actual(bad,root,formal,0),'reject changed actual form')
        case(3:5)
            call expect(.not.valid_required_named_record_out_dummy(bad,formal),'reject changed dummy semantics')
        case(6)
            call expect(valid_required_plain_record_vector_out_actual(bad,root,formal,0),'same type other IR actual is valid')
        end select
        if(j/=6)then
            d=diagnostic_t();call execute_program(bad,d,max_steps=500000_int64)
            call expect(d%code==2,'reject forged runtime')
        end if
        d=diagnostic_t();call verify_frontend(source,bad,d)
        call expect(d%code/=0,'reject malformed/source-mismatched proof')
    end do
    print '(a,i0)','PASS: named assumed-shape OUT guard assertions: ',checks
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
