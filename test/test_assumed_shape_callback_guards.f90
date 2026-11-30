! SPDX-License-Identifier: MIT
program test_assumed_shape_callback_guards
    use, intrinsic :: iso_fortran_env, only: error_unit
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    implicit none
    character(*),parameter::nl=new_line('a')
    character(*),parameter::source='module callbacks'//nl//'implicit none'//nl//'private'//nl// &
      'public :: do_work, objective'//nl//'contains'//nl//'subroutine do_work(callback,x,y)'//nl// &
      'real,intent(inout)::x(:)'//nl//'real,intent(out)::y'//nl//'interface'//nl// &
      'subroutine callback(a,b)'//nl//'implicit none'//nl// &
      'integer,parameter::wp=selected_real_kind(6,37)'//nl// &
      'real(wp),intent(in)::a(:)'//nl//'real(wp),intent(out)::b'//nl//'end subroutine'//nl//'end interface'//nl// &
      'real :: carry(2), spare(2)'//nl//'integer :: i,j'//nl// &
      'i=1'//nl//'j=2'//nl//'carry=x'//nl//'call callback(carry,spare(i))'//nl// &
      'call callback(x,y)'//nl//'end subroutine'//nl//'subroutine objective(a,b)'//nl// &
      'real,intent(in)::a(:)'//nl//'real,intent(out)::b'//nl//'b=a(1)+sin(0.0)'//nl//'end subroutine'//nl// &
      'end module'//nl//'program p'//nl//'use callbacks,only:do_work,objective'//nl//'implicit none'//nl// &
      'real :: x(2),y'//nl//'x=[3.0,4.0]'//nl//'call do_work(objective,x,y)'//nl//'end program'
    type(program_t)::p,bad
    type(diagnostic_t)::d
    integer::i,trial,call_pc,src,out,spare,other_idx,cb
    trial=0
    call parse_subset(source,p,d)
    call require(d%code==0,'parse inline assumed-shape interface')
    call verify_frontend(source,p,d)
    call require(d%code==0,'attest exact nested interface and three whole/scalar/cell source operands')
    call_pc=0;spare=0;other_idx=0
    do i=1,p%nc
        if(p%code(i)%op/=op_invoke_callback)cycle
        if(p%expressions(p%code(i)%items(2))%kind==ex_element)call_pc=i
    end do
    do i=1,p%ns
        if(p%symbols(i)%name=='spare')spare=i
    end do
    do i=1,p%ne
        if(p%expressions(i)%kind/=ex_literal.or.p%expressions(i)%typ/=ty_integer)cycle
        if(p%expressions(i)%value%i==2.and.p%expressions(i)%scope==1)other_idx=i
    end do
    call require(min(call_pc,spare,other_idx)>0,'fixtures for same-shape and wrong-cell mutants found')
    src=p%code(call_pc)%items(1);out=p%code(call_pc)%items(2);cb=p%code(call_pc)%symbol
    do trial=1,7
        bad=p
        select case(trial)
        case(1)
            bad%expressions(src)%column=bad%expressions(src)%column+1
        case(2)
            bad%symbols(cb)%column=bad%symbols(cb)%column+1
        case(3)
            bad%callback_signatures(1)%column=bad%callback_signatures(1)%column+1
        case(4)
            bad%expressions(out)%left=other_idx
        case(5)
            bad%expressions(src)%symbol=spare
        case(6)
            bad%callback_signatures(1)%profile=callback_profile_vector
        case(7)
            bad%expressions(src)%parenthesized=.true.
        end select
        if(trial<=4)call require(valid_callback_graph(bad),'structurally plausible corruption reaches independent source proof')
        if(trial==5)call require(.not.valid_callback_graph(bad),'same-owner callback IN and OUT denied')
        d=diagnostic_t()
        call verify_frontend(source,bad,d)
        call require(d%code/=0,'reject tampered shape-profile identity, slot, source binding, or selector')
    end do
    print '(a)','PASS: seven array-input callback proof mutations'
contains
    subroutine require(ok,what)
        logical,intent(in)::ok
        character(*),intent(in)::what
        if(ok)return
        write(error_unit,'(a,i0,2a)')'stage ',trial,': ',what
        if(allocated(d%message))write(error_unit,'(a)')d%message
        stop 1
    end subroutine
end program
