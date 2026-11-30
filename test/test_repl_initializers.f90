! SPDX-License-Identifier: MIT
program test_repl_initializers
    use,intrinsic::iso_fortran_env,only:int64
    use fi_ir
    use fi_parser,only:parse_subset
    use fi_frontend,only:verify_frontend
    use fi_runtime
    implicit none
    character(*),parameter::nl=new_line('a'),body='program p'//nl//'implicit none'//nl// &
        'real :: x=2.0,y=3.0'//nl
    type(program_t)::p,q,bad
    type(diagnostic_t)::d
    type(scalar_session_t)::session
    type(value_t)::v
    logical::defined
    integer::checks=0,k,j,pc,root
    call parse(body,p)
    call execute_scalar_session(session,p,d);call check(d%code==0,'initial prefix')
    call inspect_scalar_session(session,1,v,defined,d);call check(defined.and.v%r==2.0,'initialized value')
    pc=scalar_session_frontier(session)
    call parse(body//'print *,x**2,x+y'//nl,q)
    call validate_scalar_session_query(q,p%nc,d);call check(d%code==0,'two query items')
    do k=1,3
        call execute_scalar_session(session,q,d,commit=.false.)
        call check(d%code==0.and.scalar_session_frontier(session)==pc,'query does not commit/replay')
    end do
    root=p%symbols(1)%initializer_expr
    do k=1,18
        bad=p
        select case(k)
        case(1);bad%symbols(1)%initializer_expr=0
        case(2);bad%symbols(1)%initializer_expr=p%ne+1
        case(3);bad%symbols(1)%is_saved=.true.
        case(4);bad%symbols(1)%parameter_ready=.true.
        case(5);bad%symbols(1)%constant_value=value_t(tag=ty_real,r=2.0)
        case(6);bad%symbols(1)%is_parameter=.true.
        case(7);bad%code(1)%symbol=2
        case(8);bad%code(1)%a=p%symbols(2)%initializer_expr
        case(9);bad%code(1)%line=bad%code(1)%line+1
        case(10);bad%code(1)%column=bad%code(1)%column+1
        case(11);bad%code(1)%op=op_random_seed
        case(12);bad%code(1)%b=root
        case(13);bad%symbols(2)%initializer_expr=root
        case(14);bad%expressions(root)=expr_t(kind=ex_variable,typ=ty_real,symbol=1)
        case(15);bad%expressions(root)=expr_t(kind=ex_variable,typ=ty_real,symbol=2)
        case(16);bad%expressions(root)%rank=1
        case(17);bad%symbols(1)%rank=1
        case(18);bad%code(2)%symbol=1
        end select
        d=diagnostic_t();call execute_scalar_session(session,bad,d)
        call check(d%code/=0.and..not.scalar_session_tainted(session),'bad initializer preserves session')
    end do
    call parse(body//'x=5'//nl,q)
    call execute_scalar_session(session,q,d);call check(d%code==0,'mutable suffix')
    call inspect_scalar_session(session,1,v,defined,d);call check(defined.and.v%r==5.0,'mutable value retained')
    call execute_scalar_session(session,q,d)
    call inspect_scalar_session(session,1,v,defined,d);call check(d%code==0.and.v%r==5.0,'initializers not replayed')
    call parse(body//'print *,x'//nl,q)
    q%code(q%nc)%items=[(q%code(q%nc)%items(1),j=1,64)]
    d=diagnostic_t();call validate_scalar_session_query(q,p%nc,d);call check(d%code==0,'64 items admitted')
    q%code(q%nc)%items=[(q%code(q%nc)%items(1),j=1,65)]
    d=diagnostic_t();call validate_scalar_session_query(q,p%nc,d);call check(d%code/=0,'65 items rejected')
    q%code(q%nc)%items=[integer::]
    d=diagnostic_t();call validate_scalar_session_query(q,p%nc,d);call check(d%code/=0,'empty query list rejected')
    print *,checks,' initialized REPL checks passed'
contains
    subroutine parse(source,prog)
        character(*),intent(in)::source
        type(program_t),intent(out)::prog
        d=diagnostic_t();call parse_subset(source//'end program p'//nl,prog,d)
        if(d%code==0)call verify_frontend(source//'end program p'//nl,prog,d)
        call check(d%code==0,'parser and frontend')
    end subroutine
    subroutine check(ok,label)
        logical,intent(in)::ok
        character(*),intent(in)::label
        checks=checks+1
        if(.not.ok)then
            print *,'FAIL ',label,k
            if(allocated(d%message))print *,d%message
            stop 1
        end if
    end subroutine
end program
