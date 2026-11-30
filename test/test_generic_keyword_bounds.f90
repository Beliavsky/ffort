! SPDX-License-Identifier: MIT
program test_generic_keyword_bounds
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program
    implicit none
    character(*),parameter::nl=new_line('a')
    character(*),parameter::module_source= &
        'module overloads'//nl//'implicit none'//nl// &
        'interface f'//nl//'module procedure f_short,f_long'//nl//'end interface'//nl// &
        'interface change'//nl//'module procedure s_short,s_long'//nl//'end interface'//nl// &
        'interface named'//nl//'module procedure n_int,n_real'//nl//'end interface'//nl// &
        'interface named_change'//nl//'module procedure t_int,t_real'//nl//'end interface'//nl// &
        'contains'//nl// &
        'integer function f_short(x) result(v)'//nl//'real,intent(in)::x'//nl// &
        'v=int(x)'//nl//'end function'//nl// &
        'integer function f_long(y,extra) result(v)'//nl//'integer,intent(in)::y'//nl// &
        'integer,optional,intent(in)::extra'//nl//'v=y'//nl// &
        'if(present(extra))v=v+extra'//nl//'end function'//nl// &
        'subroutine s_short(x)'//nl//'real,intent(inout)::x'//nl//'x=x+1.0'//nl//'end subroutine'//nl// &
        'subroutine s_long(y,extra)'//nl//'integer,intent(inout)::y'//nl// &
        'integer,optional,intent(in)::extra'//nl//'y=y+1'//nl// &
        'if(present(extra))y=y+extra'//nl//'end subroutine'//nl// &
        'integer function n_int(ix) result(v)'//nl//'integer,intent(in)::ix'//nl//'v=ix'//nl//'end function'//nl// &
        'real function n_real(rx) result(v)'//nl//'real,intent(in)::rx'//nl//'v=rx'//nl//'end function'//nl// &
        'subroutine t_int(ix)'//nl//'integer,intent(inout)::ix'//nl//'ix=ix+1'//nl//'end subroutine'//nl// &
        'subroutine t_real(rx)'//nl//'real,intent(inout)::rx'//nl//'rx=rx+1.0'//nl//'end subroutine'//nl// &
        'end module'//nl
    character(*),parameter::head=module_source//'program p'//nl//'use overloads'//nl// &
        'implicit none'//nl//'integer::i'//nl//'real::r'//nl//'i=5'//nl//'r=2.0'//nl
    type(program_t)::p,q
    type(diagnostic_t)::d
    character(:),allocatable::source
    integer::checks=0,e,c,k
    ! One actual argument, two selected formals: the shorter candidate must reject
    ! an absent keyword before indexing its one-element args array.
    call good('if(f(y=5)/=5)error stop 1','function missing keyword in shorter candidate')
    call good('call change(y=i)'//nl//'if(i/=6)error stop 1','subroutine shorter candidate')
    call good('if(f(extra=3,y=5)/=8)error stop 1','reordered function keywords')
    call good('call change(extra=3,y=i)'//nl//'if(i/=9)error stop 1','reordered subroutine keywords')
    call good('if(f(5,extra=3)/=8)error stop 1','positional plus keyword')
    call good('if(f(x=2.0)/=2)error stop 1','shorter selected function')
    call good('call change(x=r)'//nl//'if(r/=3.0)error stop 1','shorter selected subroutine')
    call good('if(named(rx=2.0)/=2.0)error stop 1','same arity different names function')
    call good('call named_change(rx=r)'//nl//'if(r/=3.0)error stop 1','same arity different names subroutine')
    call reject('i=f(missing=5)','unknown function keyword')
    call reject('call change(missing=i)','unknown subroutine keyword')
    call reject('i=f(y=1.0)','no matching keyword type')
    call reject('i=f(y=5,y=6)','duplicate function keyword')
    call reject('call change(y=i,y=i)','duplicate subroutine keyword')
    call reject('i=f(extra=1)','missing required chosen formal')
    source=head//'i=f(y=5)'//nl//'call change(y=i)'//nl//'end program'//nl
    d=diagnostic_t();call parse_subset(source,p,d);call check(d%code==0,'mutation fixture parses')
    e=0;c=0
    do k=1,p%ne
        if(p%expressions(k)%generic_id>0)e=k
    end do
    do k=1,p%nc
        if(p%code(k)%generic_id>0)c=k
    end do
    call check(e>0.and.c>0,'function and subroutine generic metadata present')
    do k=1,8
        q=p
        select case(k)
        case(1);q%expressions(e)%symbol=q%generics(1)%procedures(1)
        case(2);q%code(c)%symbol=q%generics(2)%procedures(1)
        case(3);q%expressions(e)%generic_id=0
        case(4);q%code(c)%generic_id=0
        case(5);q%generics(1)%nprocedures=1
        case(6);q%generics(2)%nprocedures=1
        case(7);q%generics(1)%procedure_names(2)='f_short'
        case(8);q%generics(2)%procedure_names(2)='s_short'
        end select
        d=diagnostic_t();call verify_frontend(source,q,d)
        call check(d%code/=0,'changed generic winner/identity rejected')
    end do
    print *,checks,' generic candidate keyword bounds checks passed'
contains
    subroutine good(body,label)
        character(*),intent(in)::body,label
        type(program_t)::prog
        character(:),allocatable::text
        text=head//body//nl//'end program'//nl
        d=diagnostic_t();call parse_subset(text,prog,d)
        call check(d%code==0,label//' parse')
        call verify_frontend(text,prog,d)
        call check(d%code==0,label//' frontend')
        call execute_program(prog,d)
        call check(d%code==0,label//' execution')
    end subroutine
    subroutine reject(body,label)
        character(*),intent(in)::body,label
        type(program_t)::prog
        character(:),allocatable::text
        text=head//body//nl//'end program'//nl
        d=diagnostic_t();call parse_subset(text,prog,d)
        if(d%code==0)call verify_frontend(text,prog,d)
        call check(d%code/=0,label)
    end subroutine
    subroutine check(ok,label)
        logical,intent(in)::ok
        character(*),intent(in)::label
        checks=checks+1
        if(.not.ok)then
            print *,'FAIL: ',label
            if(allocated(d%message))print *,d%message
            error stop 1
        end if
    end subroutine
end program
