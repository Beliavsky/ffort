! SPDX-License-Identifier: MIT
program test_optional_owned_integer_pointer_guards
    use, intrinsic :: iso_fortran_env, only: int64
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program
    implicit none
    character(*),parameter::nl=new_line('a')
    character(*),parameter::source='module days_mod'//nl//'implicit none'//nl//'contains'//nl// &
      'subroutine f(n,p)'//nl//'integer,intent(in)::n'//nl// &
      'integer,pointer,optional::p(:)'//nl//'if (present(p)) then'//nl// &
      'allocate(p(n))'//nl//'p(1)=41'//nl//'p(1)=p(1)+1'//nl//'end if'//nl//'end subroutine'//nl//'end module'//nl// &
      'program main'//nl//'use days_mod'//nl//'implicit none'//nl// &
      'integer,pointer::x(:),y(:)'//nl//'call f(2)'//nl//'call f(2,x)'//nl// &
      'if (.not.associated(x)) error stop 1'//nl//'if (x(1)/=42) error stop 2'//nl// &
      'deallocate(x)'//nl//'if (associated(x)) error stop 3'//nl//'end program'
    type(program_t)::good,bad
    type(diagnostic_t)::d
    integer::j,k,s,o,formal,callpc,absentpc,allocpc,putpc,root,readroot,checks
    checks=0;j=0;s=0;o=0;formal=0;callpc=0;absentpc=0;allocpc=0;putpc=0;readroot=0
    call parse_subset(source,good,d);call expect(d%code==0,'parse')
    call verify_frontend(source,good,d);call expect(d%code==0,'bind')
    call execute_program(good,d,max_steps=500000_int64);call expect(d%code==0,'execute')
    do k=1,good%ns
        if(good%symbols(k)%name=='x')s=k
        if(good%symbols(k)%name=='y')o=k
        if(good%symbols(k)%name=='p')formal=k
    end do
    do k=1,good%nc
        if(good%code(k)%op==op_call)then
            if(good%code(k)%items(2)==0)then
                absentpc=k
            else
                callpc=k
            end if
        end if
        if(good%code(k)%op==op_allocate)allocpc=k
        if(good%code(k)%op==op_assign.and.good%code(k)%symbol==formal)putpc=k
    end do
    do k=1,good%ne
        if(good%expressions(k)%kind==ex_element.and.good%expressions(k)%symbol==formal)readroot=k
    end do
    call expect(min(s,o,formal,callpc,absentpc,allocpc,putpc,readroot)>0,'find proof anchors')
    root=good%code(callpc)%items(2)
    call expect(valid_optional_owned_integer_pointer_dummy(good,formal),'written no-INTENT formal')
    call expect(.not.valid_intentless_pointer_dummy(good,formal),'legacy borrowing proof not broadened')
    call expect(valid_main_fresh_integer_pointer_actual(good,root,formal,0),'supplied actual profile')
    call expect(valid_main_fresh_integer_pointer_actual(good,0,formal,0),'omitted actual profile')
    call expect(valid_owned_pointer_allocation(good,good%code(allocpc)),'allocation profile')
    call expect(valid_owned_pointer_element_store(good,good%code(putpc)),'element store profile')
    do j=1,10
        bad=good
        select case(j)
        case(1);bad%expressions(root)%parenthesized=.true.
        case(2);bad%code(callpc)%generic_id=99
        case(3);bad%symbols(formal)%is_optional=.false.
        case(4);bad%code(allocpc)%target=allocpc+1
        case(5);bad%code(putpc)%b=0
        case(6);bad%expressions(root)%symbol=o
        case(7);bad%code(absentpc)%items(2)=root
        case(8);bad%expressions(readroot)%parenthesized=.true.
        case(9);bad%code(absentpc)%bound_type=-1
        case(10);bad%code(absentpc)%lexical_block=1
        end select
        if(j<=5.or.j>=8)then
            d=diagnostic_t();call execute_program(bad,d,max_steps=500000_int64)
            call expect(d%code==2,'reject forged runtime form')
            if(j==8)call expect(index(d%message,'bounded scalar element reads')>0,'checked formal scalar read shape')
        end if
        d=diagnostic_t();call verify_frontend(source,bad,d)
        call expect(d%code/=0,'reject source mismatch')
    end do
    print '(a,i0)','PASS: optional owned INTEGER POINTER guard assertions: ',checks
contains
    subroutine expect(ok,label)
        logical,intent(in)::ok
        character(*),intent(in)::label
        if(ok)then
            checks=checks+1
            return
        end if
        print *,j,label
        if(allocated(d%message)) print *,d%message
        error stop 1
    end subroutine
end program
