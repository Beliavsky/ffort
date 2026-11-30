! SPDX-License-Identifier: MIT
program test_nested_owned_view_runtime_guards
    use, intrinsic :: iso_fortran_env, only: int64,error_unit
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_runtime, only: execute_program
    implicit none
    character(*),parameter :: nl=new_line('a')
    character(*),parameter :: source='module m'//nl//'implicit none'//nl// &
        'type :: date_cell'//nl//'integer :: year=0'//nl//'end type'//nl// &
        'type :: day'//nl//'type(date_cell) :: date'//nl//'integer :: serial=0'//nl//'end type'//nl// &
        'type :: series'//nl//'type(day),allocatable:: xx(:)'//nl//'end type'//nl// &
        'type :: basket'//nl//'character(12),allocatable:: sym(:)'//nl//'type(series),allocatable:: dd(:)'//nl// &
        'end type'//nl//'contains'//nl// &
        'subroutine visit(x,want)'//nl//'type(basket),intent(in),target :: x'//nl// &
        'integer,intent(in) :: want'//nl//'type(day),pointer :: z(:)'//nl//'integer :: i'//nl// &
        'i=1'//nl//'z=>x%dd(i)%xx'//nl//'i=2'//nl// &
        'if(size(z)/=1) error stop 1'//nl//'if(number(z(-4))/=want) error stop 2'//nl// &
        'z=>x%dd(i)%xx'//nl//'if(size(z)/=0) error stop 3'//nl//'end subroutine'//nl// &
        'integer function number(x) result(n)'//nl//'type(day),intent(in) :: x'//nl//'n=x%serial'//nl// &
        'end function'//nl//'end module'//nl//'program p'//nl//'use m'//nl//'implicit none'//nl// &
        'type(basket) :: left,right'//nl// &
        'allocate(left%sym(2))'//nl//'left%sym(1)="L"'//nl//'allocate(left%dd(2))'//nl// &
        'allocate(left%dd(1)%xx(-4:-4))'//nl//'allocate(left%dd(2)%xx(0))'//nl// &
        'left%dd(1)%xx(-4)%serial=14'//nl// &
        'allocate(right%sym(2))'//nl//'right%sym(1)="R"'//nl//'allocate(right%dd(2))'//nl// &
        'allocate(right%dd(1)%xx(-4:-4))'//nl//'allocate(right%dd(2)%xx(0))'//nl// &
        'right%dd(1)%xx(-4)%serial=42'//nl// &
        'call visit(left,14)'//nl//'if(left%dd(1)%xx(-4)%serial/=14) error stop 4'//nl// &
        'call visit(right,42)'//nl//'if(right%dd(1)%xx(-4)%serial/=42) error stop 5'//nl// &
        'if(left%sym(1)/="L".or.right%sym(1)/="R") error stop 6'//nl// &
        'deallocate(left%dd)'//nl//'deallocate(right%dd)'//nl//'end program'
    type(program_t)::p,bad
    type(diagnostic_t)::d
    integer::trial,i,pointer_root,actual,target_dummy,element,element_dummy,sz,first_bind,r,shape
    trial=0;pointer_root=0;actual=0;target_dummy=0;element=0;element_dummy=0;sz=0;first_bind=0;shape=0
    call parse_subset(source,p,d)
    call require(d%code==0,'parses')
    call execute_program(p,d,max_steps=50000_int64)
    call require(d%code==0,'distinct owners survive readonly access and teardown')
    do i=1,p%nc
        if(valid_readonly_owned_view_association(p,p%code(i)).and.first_bind==0)first_bind=i
        if(p%code(i)%op/=op_call.or.actual/=0)cycle
        r=p%procedures(p%code(i)%symbol)%args(1)
        if(.not.valid_readonly_owned_target_dummy(p,r))cycle
        target_dummy=r;actual=p%code(i)%items(1)
    end do
    do i=1,p%ne
        if(valid_readonly_owned_view_ref(p,i).and.sz==0)sz=i
        if(p%expressions(i)%kind/=ex_user_call.or.element/=0)cycle
        r=p%expressions(i)%args(1)
        if(.not.valid_readonly_owned_view_element(p,r))cycle
        element=r;element_dummy=p%procedures(p%expressions(i)%symbol)%args(1)
    end do
    call require(min(first_bind,target_dummy,actual,element,element_dummy,sz)>0,'canonical IR nodes')
    pointer_root=p%code(first_bind)%a
    do trial=1,8
        bad=p
        select case(trial)
        case(1)
            bad%symbols(target_dummy)%dummy_intent=3
        case(2)
            bad%symbols(p%expressions(actual)%symbol)%is_saved=.true.
        case(3)
            bad%expressions(pointer_root)%left=pointer_root
        case(4)
            bad%expressions(element)%parenthesized=.true.
        case(5)
            bad%symbols(element_dummy)%dummy_intent=3
        case(6)
            bad%expressions(sz)%typ=ty_integer
        case(7)
            bad%code(first_bind)%op=op_continue
            bad%code(first_bind)%a=0
            bad%code(first_bind)%symbol=0
        case(8)
            shape=bad%expressions(element)%left
            bad%expressions(shape)%kind=ex_literal
            bad%expressions(shape)%left=0
            bad%expressions(shape)%op=''
            bad%expressions(shape)%value=value_t(tag=ty_integer,i=-3_int64)
        end select
        d=diagnostic_t()
        call execute_program(bad,d,max_steps=50000_int64)
        call require(d%code==2,'runtime fail-closed')
        if(trial==7)call require(index(d%message,'undefined')>0,'first access without association')
        if(trial==8)call require(index(d%message,'out of bounds')>0,'view subscript checked')
    end do
    print '(a)','PASS: two detached nested TARGET owners and eight native view guards'
contains
    subroutine require(ok,msg)
        logical,intent(in)::ok
        character(*),intent(in)::msg
        if(ok)return
        write(error_unit,'(i0,2a)')trial,': ',msg
        if(allocated(d%message))write(error_unit,'(a)')d%message
        stop 1
    end subroutine
end program
