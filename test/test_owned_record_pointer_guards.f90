! SPDX-License-Identifier: MIT
program test_owned_record_pointer_guards
    use, intrinsic :: iso_fortran_env, only: int64
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program
    implicit none
    character(*),parameter::nl=new_line('a')
    character(*),parameter::source='module chronology'//nl//'implicit none'//nl// &
      'type :: months'//nl//'integer :: y=2000'//nl//'end type'//nl//'contains'//nl// &
      'subroutine create(n,v)'//nl//'integer, intent(in) :: n'//nl// &
      'type(months), pointer :: v(:)'//nl//'allocate(v(n))'//nl//'v(1)%y=1981'//nl// &
      'end subroutine'//nl//'end module'//nl//'program test'//nl//'use chronology'//nl//'implicit none'//nl// &
      'type(months), pointer::m(:), other(:)'//nl//'call create(2,m)'//nl// &
      'if(.not.associated(m)) error stop 1'//nl//'if(m(1)%y/=1981) error stop 2'//nl// &
      'deallocate(m)'//nl//'end program'
    type(program_t)::good,bad
    type(diagnostic_t)::d
    integer::j,k,s,output,formal,n,callpc,allocpc,root,checks,other
    checks=0;j=0;s=0;output=0;formal=0;n=0;callpc=0;allocpc=0;other=0
    call parse_subset(source,good,d);call expect(d%code==0,'parse')
    call verify_frontend(source,good,d);call expect(d%code==0,'bind')
    call execute_program(good,d,max_steps=500000_int64);call expect(d%code==0,'execute')
    do k=1,good%ns
        if(good%symbols(k)%name=='m')output=k
        if(good%symbols(k)%name=='other')other=k
        if(good%symbols(k)%name=='v')formal=k
        if(good%symbols(k)%name=='n')n=k
    end do
    do k=1,good%nc
        if(good%code(k)%op==op_call)callpc=k
        if(good%code(k)%op==op_allocate)allocpc=k
    end do
    call expect(min(output,formal,n,callpc,allocpc,other)>0,'fixture anchors')
    s=good%symbols(formal)%scope
    root=good%code(callpc)%items(2)
    call expect(valid_main_owned_record_pointer(good,output),'explicit caller pointer')
    call expect(valid_intentless_owned_record_pointer(good,formal),'written pointer without intent')
    call expect(valid_owned_record_pointer_actual(good,root,formal,0),'exact whole association metadata')
    call expect(valid_owned_record_pointer_allocation(good,good%code(allocpc)),'exact allocation metadata')
    do j=1,6
        bad=good
        select case(j)
        case(1);bad%expressions(root)%parenthesized=.true.
        case(2);bad%code(allocpc)%target=allocpc+1
        case(3);bad%symbols(n)%dummy_intent=3
        case(4);bad%symbols(formal)%is_optional=.true.
        case(5);bad%code(allocpc)%items(2)=root
        case(6);bad%expressions(root)%symbol=other
        end select
        select case(j)
        case(1);call expect(.not.valid_owned_record_pointer_actual(bad,root,formal,0),'reject parenthesized actual')
        case(2,5);call expect(.not.valid_owned_record_pointer_allocation(bad,bad%code(allocpc)),'reject allocation tamper')
        case(3,4);call expect(.not.valid_intentless_owned_record_pointer(bad,formal),'reject altered formal profile')
        case(6);call expect(valid_owned_record_pointer_actual(bad,root,formal,0),'other pointer is valid IR by itself')
        end select
        if(j/=6)then
            d=diagnostic_t();call execute_program(bad,d,max_steps=500000_int64)
            call expect(d%code==2,'reject malformed runtime profile')
        end if
        d=diagnostic_t();call verify_frontend(source,bad,d)
        call expect(d%code/=0,'reject malformed or substituted source')
    end do
    print '(a,i0)','PASS: private owned record POINTER guard checks: ',checks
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
