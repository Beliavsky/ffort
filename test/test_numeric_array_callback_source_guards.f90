! SPDX-License-Identifier: MIT
program test_numeric_array_callback_source_guards
    use, intrinsic :: iso_fortran_env, only: error_unit
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    implicit none
    character(*),parameter :: nl=new_line('a')
    character(*),parameter :: source='module m'//nl//'implicit none'//nl//'private'//nl// &
        'public :: borrowed,owned,objective'//nl//'abstract interface'//nl//'subroutine signature(n,x,f)'//nl// &
        'implicit none'//nl//'integer,intent(in)::n'//nl//'real,intent(in)::x(*)'//nl//'real,intent(out)::f'//nl// &
        'end subroutine'//nl//'end interface'//nl//'contains'//nl// &
        'subroutine objective(n,x,f)'//nl//'integer,intent(in)::n'//nl//'real,intent(in)::x(*)'//nl// &
        'real,intent(out)::f'//nl//'f=x(n)+x(1)'//nl//'end subroutine'//nl// &
        'subroutine borrowed(calc,n,x,f)'//nl//'procedure(signature)::calc'//nl//'integer,intent(in)::n'//nl// &
        'real,intent(in)::x(*)'//nl//'real,intent(out)::f'//nl//'call calc(n,x,f)'//nl//'end subroutine'//nl// &
        'subroutine owned(calc,n,f)'//nl//'procedure(signature)::calc'//nl//'integer,intent(in)::n'//nl// &
        'real,intent(out)::f'//nl//'real :: primary(-2:0),spare(-2:0)'//nl// &
        'primary=[1.0,2.0,3.0]'//nl//'spare=[4.0,5.0,6.0]'//nl//'call calc(n,primary,f)'//nl// &
        'end subroutine'//nl//'end module'//nl//'program demo'//nl//'use m,only:borrowed,owned,objective'//nl// &
        'implicit none'//nl//'real::values(3),answer'//nl//'values=[4.0,5.0,6.0]'//nl// &
        'call borrowed(objective,2,values,answer)'//nl//"write(*,'(f5.1)')answer"//nl// &
        'call owned(objective,3,answer)'//nl//"write(*,'(f5.1)')answer"//nl//'end program'
    type(program_t)::p,bad
    type(diagnostic_t)::d
    integer::j,trial,v,pc,borrow_pc,alternate,owned_root,borrowed_root,n_root,out_root
    trial=0
    call parse_subset(source,p,d)
    call expect(d%code==0,'parse fixed and borrowed x(*) callback actuals')
    call verify_frontend(source,p,d)
    call expect(d%code==0,'independently check the callback profile and both vector bindings')
    pc=0;borrow_pc=0;alternate=0
    do j=1,p%nc
        if(p%code(j)%op/=op_invoke_callback)cycle
        v=p%expressions(p%code(j)%items(2))%symbol
        if(p%symbols(v)%name=='primary')pc=j
        if(p%symbols(v)%assumed_size)borrow_pc=j
    end do
    do j=1,p%ns
        if(p%symbols(j)%name=='spare')alternate=j
    end do
    call expect(min(pc,borrow_pc,alternate)>0,'both callback views and a same-shaped local alternative found')
    owned_root=p%code(pc)%items(2);borrowed_root=p%code(borrow_pc)%items(2)
    n_root=p%code(pc)%items(1);out_root=p%code(pc)%items(3)
    call expect(valid_callback_graph(p),'immutable graph accepts both valid associations')
    do trial=1,8
        bad=p
        select case(trial)
        case(1)
            bad%expressions(owned_root)%symbol=alternate
        case(2)
            bad%expressions(owned_root)%column=bad%expressions(owned_root)%column+1
        case(3)
            bad%expressions(borrowed_root)%column=bad%expressions(borrowed_root)%column+1
        case(4)
            bad%expressions(n_root)%column=bad%expressions(n_root)%column+1
        case(5)
            bad%expressions(out_root)%column=bad%expressions(out_root)%column+1
        case(6)
            bad%callback_signatures(1)%column=bad%callback_signatures(1)%column+1
        case(7)
            bad%expressions(borrowed_root)%extent=1
        case(8)
            bad%expressions(owned_root)%parenthesized=.true.
        end select
        if(trial<=6)call expect(valid_callback_graph(bad),'same-shape/source-coordinate mutation survives graph proof')
        d=diagnostic_t()
        call verify_frontend(source,bad,d)
        call expect(d%code/=0,'reject altered vector binding, operand occurrence, profile occurrence or shape')
    end do
    print '(a)','PASS: eight numeric array callback source mutations'
contains
    subroutine expect(ok,message)
        logical,intent(in)::ok
        character(*),intent(in)::message
        if(ok)return
        write(error_unit,'(a,i0,2a)')'case ',trial,': ',message
        if(allocated(d%message))write(error_unit,'(a)')d%message
        stop 1
    end subroutine
end program
