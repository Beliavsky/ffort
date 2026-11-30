! SPDX-License-Identifier: MIT
program test_scalar_callback_source_guards
    use, intrinsic :: iso_fortran_env, only: error_unit
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    implicit none
    character(*),parameter :: nl=new_line('a')
    character(*),parameter :: source='module m'//nl//'implicit none'//nl//'private'//nl// &
        'public :: apply,relay,twice,thrice'//nl//'abstract interface'//nl// &
        'subroutine signature(x,y)'//nl//'implicit none'//nl//'real,intent(in)::x'//nl//'real,intent(out)::y'//nl// &
        'end subroutine'//nl//'end interface'//nl//'contains'//nl// &
        'subroutine twice(x,y)'//nl//'real,intent(in)::x'//nl//'real,intent(out)::y'//nl//'y=2*x'//nl//'end subroutine'//nl// &
        'subroutine thrice(x,y)'//nl//'real,intent(in)::x'//nl//'real,intent(out)::y'//nl//'y=3*x'//nl//'end subroutine'//nl// &
        'subroutine apply(calc,x,y)'//nl//'procedure(signature)::calc'//nl// &
        'real,intent(in)::x'//nl//'real,intent(out)::y'//nl//'call calc(x,y)'//nl//'end subroutine'//nl// &
        'subroutine relay(calc,x,y)'//nl//'procedure(signature)::calc'//nl// &
        'real,intent(in)::x'//nl//'real,intent(out)::y'//nl//'call apply(y=y,x=x,calc=calc)'//nl// &
        'end subroutine'//nl//'end module'//nl//'program demo'//nl//'use m,only:relay,twice,thrice'//nl// &
        'implicit none'//nl//'real::y'//nl//'call relay(y=y,calc=twice,x=3.0)'//nl// &
        "write(*,'(f4.1)')y"//nl//'end program'
    type(program_t)::p,bad
    type(diagnostic_t)::d
    integer::j,trial,alt,pc,callback,static,forward
    trial=0
    call parse_subset(source,p,d)
    call expect(d%code==0,'parse scalar callbacks and relay')
    call verify_frontend(source,p,d)
    call expect(d%code==0,'independently check abstract declaration, both slots and invocation')
    alt=0;pc=0;callback=0;static=0;forward=0
    do j=1,p%np
        if(p%procedures(j)%name=='thrice')alt=j
    end do
    do j=1,p%nc
        if(p%code(j)%op==op_invoke_callback)pc=j
    end do
    do j=1,p%ne
        if(p%expressions(j)%kind/=ex_callback_actual)cycle
        if(p%expressions(j)%left==0)then
            static=j
        else
            forward=j
        end if
    end do
    call expect(min(alt,pc,static,forward)>0,'procedure, slots and indirect CALL found')
    callback=p%code(pc)%symbol
    do trial=1,8
        bad=p
        select case(trial)
        case(1)
            bad%expressions(static)%symbol=alt
        case(2)
            bad%expressions(static)%column=bad%expressions(static)%column+1
        case(3)
            bad%expressions(forward)%column=bad%expressions(forward)%column-1
        case(4)
            bad%code(pc)%column=bad%code(pc)%column+1
        case(5)
            bad%symbols(callback)%column=bad%symbols(callback)%column+1
        case(6)
            bad%callback_signatures(1)%column=bad%callback_signatures(1)%column+1
        case(7)
            bad%expressions(static)%parenthesized=.true.
        case(8)
            bad%code(pc)%items(2)=bad%code(pc)%items(1)
        end select
        if(trial<=6)call expect(valid_callback_graph(bad),'forged source identity survives structural graph')
        d=diagnostic_t()
        call verify_frontend(source,bad,d)
        call expect(d%code/=0,'reject altered source of callback static target, relay, signature, or CALL')
    end do
    print '(a)','PASS: eight scalar callback source mutations'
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
