! SPDX-License-Identifier: MIT
program test_contained_callback_source_guards
    use, intrinsic :: iso_fortran_env, only: error_unit
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    implicit none
    character(*),parameter :: nl=new_line('a')
    character(*),parameter :: source='module m'//nl//'implicit none'//nl//'private'//nl// &
        'public :: host'//nl//'abstract interface'//nl//'subroutine signature(x,y)'//nl// &
        'implicit none'//nl//'real,intent(in)::x'//nl//'real,intent(out)::y'//nl// &
        'end subroutine'//nl//'end interface'//nl//'contains'//nl// &
        'subroutine host(y)'//nl//'real,intent(out)::y'//nl//'real :: bias,backup'//nl// &
        'bias=10.0'//nl//'backup=30.0'//nl//'call relay(local_value,2.0,y)'//nl//'contains'//nl// &
        'subroutine local_value(x,y)'//nl//'real,intent(in)::x'//nl//'real,intent(out)::y'//nl// &
        'y=x+bias'//nl//'end subroutine'//nl// &
        'subroutine local_other(x,y)'//nl//'real,intent(in)::x'//nl//'real,intent(out)::y'//nl// &
        'y=x+backup'//nl//'end subroutine'//nl//'end subroutine'//nl// &
        'subroutine relay(calc,x,y)'//nl//'procedure(signature)::calc'//nl// &
        'real,intent(in)::x'//nl//'real,intent(out)::y'//nl//'call leaf(y=y,calc=calc,x=x)'//nl//'end subroutine'//nl// &
        'subroutine leaf(calc,x,y)'//nl//'procedure(signature)::calc'//nl// &
        'real,intent(in)::x'//nl//'real,intent(out)::y'//nl//'call calc(x,y)'//nl//'end subroutine'//nl// &
        'end module'//nl//'program demo'//nl//'use m,only:host'//nl//'implicit none'//nl// &
        'real::y'//nl//'call host(y)'//nl//"write(*,'(f5.1)')y"//nl//'end program'
    type(program_t)::p,bad
    type(diagnostic_t)::d
    integer::j,trial,host,local,other,backup,static,forward,capture,store
    trial=0
    call parse_subset(source,p,d)
    call expect(d%code==0,'parse contained callback with read-only parent scalar and relay')
    call verify_frontend(source,p,d)
    call expect(d%code==0,'verify declaring host, exact target name and capture')
    host=0;local=0;other=0;backup=0;static=0;forward=0;capture=0;store=0
    do j=1,p%np
        select case(p%procedures(j)%name)
        case('host');host=j
        case('local_value');local=j
        case('local_other');other=j
        end select
    end do
    do j=1,p%ns
        if(p%symbols(j)%name=='backup')backup=j
    end do
    call expect(min(host,local,other,backup)>0,'host and both contained targets found')
    do j=1,p%ne
        associate(e=>p%expressions(j))
        if(e%kind==ex_callback_actual)then
            if(e%left==0)static=j
            if(e%left/=0)forward=j
        end if
        if(e%scope/=local.or.e%kind/=ex_variable)cycle
        if(p%symbols(e%symbol)%scope==host)capture=j
        end associate
    end do
    do j=1,p%nc
        if(p%code(j)%scope==local.and.p%code(j)%op==op_assign)store=j
    end do
    call expect(min(static,forward,capture,store)>0,'actuals and captured read found')
    do trial=1,8
        bad=p
        select case(trial)
        case(1)
            bad%expressions(static)%symbol=other
        case(2)
            bad%expressions(static)%column=bad%expressions(static)%column+1
        case(3)
            bad%expressions(capture)%symbol=backup
        case(4)
            bad%expressions(capture)%column=bad%expressions(capture)%column+1
        case(5)
            bad%expressions(static)%scope=0
        case(6)
            bad%procedures(local)%parent_procedure=0
        case(7)
            bad%expressions(forward)%left=p%expressions(static)%symbol
        case(8)
            bad%code(store)%symbol=backup
        end select
        if(trial<=4)call expect(valid_callback_graph(bad),'same-profile or shifted occurrence survives structural graph')
        d=diagnostic_t()
        call verify_frontend(source,bad,d)
        call expect(d%code/=0,'reject substituted target, lexical host, capture occurrence or relay')
    end do
    print '(a)','PASS: eight contained callback source mutations'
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
