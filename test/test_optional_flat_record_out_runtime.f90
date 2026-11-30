! SPDX-License-Identifier: MIT
program test_optional_flat_record_out_runtime
    use, intrinsic :: iso_fortran_env, only: int64,error_unit
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_runtime, only: execute_program
    implicit none
    character(*),parameter :: nl=new_line('a')
    character(*),parameter :: source='module m'//nl//'implicit none'//nl// &
        'type :: cell'//nl//'integer :: code=13,unwritten'//nl//'end type'//nl// &
        'contains'//nl//'subroutine fill(one,other,rows)'//nl// &
        'type(cell),intent(out),optional :: one,other,rows(0:)'//nl// &
        'type(cell) :: seed'//nl// &
        'if(present(one))one%code=7'//nl//'if(present(other))other%code=8'//nl// &
        'if(present(rows))then'//nl// &
        'if(size(rows)/=2.or.lbound(rows,1)/=0) error stop 1'//nl// &
        'rows(0)=seed'//nl//'end if'//nl//'end subroutine'//nl// &
        'subroutine relay(a,b)'//nl//'type(cell),intent(out),optional :: a,b(:)'//nl// &
        'call fill(one=a,rows=b)'//nl//'end subroutine'//nl// &
        'end module'//nl//'program p'//nl//'use m'//nl//'implicit none'//nl// &
        'integer,parameter:: two=2'//nl//'type(cell) :: v(-1:two-2),scalar,other'//nl// &
        'scalar%code=-4'//nl//'scalar%unwritten=88'//nl//'v(-1)%unwritten=88'//nl// &
        'call relay()'//nl//'call relay(scalar,v)'//nl// &
        'if(scalar%code/=7.or.v(-1)%code/=13)error stop 2'//nl// &
        'if(v(0)%code/=13)error stop 3'//nl//'call fill(scalar,other,v)'//nl// &
        'if(other%code/=8)error stop 4'//nl//'end program'
    type(program_t)::p,bad
    type(diagnostic_t)::d
    integer::trial,j,k,rows,one,actual,s,store,call_pc,read_scalar,read_vector
    trial=0;rows=0;one=0;actual=0;store=0;call_pc=0;read_scalar=0;read_vector=0
    call parse_subset(source,p,d)
    call require(d%code==0,'parser admits bounded output envelope')
    call execute_program(p,d,max_steps=100000_int64)
    call require(d%code==0,'native successful reset, fixed remap, and forwarding')
    do j=1,p%nc
        if(valid_local_flat_record_element_assignment(p,p%code(j)))store=j
        if(p%code(j)%op/=op_call.or.p%code(j)%scope/=0)cycle
        if(p%procedures(p%code(j)%symbol)%name/='fill')cycle
        call_pc=j
        one=p%procedures(p%code(j)%symbol)%args(1);rows=p%procedures(p%code(j)%symbol)%args(3)
        actual=p%code(j)%items(3)
    end do
    call require(min(rows,one,actual,store,call_pc)>0,'matching call descriptors')
    s=p%expressions(actual)%symbol
    do j=1,p%ne
        if(p%expressions(j)%kind/=ex_component.or.p%expressions(j)%scope/=0.or.p%expressions(j)%symbol/=1)cycle
        if(p%expressions(j)%left<1)cycle
        k=p%expressions(p%expressions(j)%left)%symbol
        if(p%symbols(k)%name=='scalar')read_scalar=j
        if(p%symbols(k)%name=='v'.and.read_vector==0)read_vector=j
    end do
    call require(min(read_scalar,read_vector)>0,'valid caller field observations')
    do trial=1,10
        bad=p
        select case(trial)
        case(1)
            bad%symbols(rows)%dummy_intent=3
        case(2)
            bad%symbols(rows)%is_optional=.false.
        case(3)
            bad%symbols(one)%is_target=.true.
        case(4)
            bad%symbols(s)%upper_bound=1_int64
        case(5)
            bad%expressions(actual)%extent=1_int64
        case(6)
            bad%code(store)%b=0
        case(7)
            bad%code(call_pc)%items(2)=bad%code(call_pc)%items(1)
        case(8)
            bad%expressions(read_scalar)%symbol=2
        case(9)
            bad%expressions(read_vector)%symbol=2
        case(10)
            bad%expressions(actual)%parenthesized=.true.
        end select
        d=diagnostic_t()
        call execute_program(bad,d,max_steps=100000_int64)
        call require(d%code==2,'fails closed without reading old storage')
        if(trial==8.or.trial==9)call require(index(d%message,'uninitialized')>0,'unwritten field stays undefined')
    end do
    print '(a)','PASS: ten native optional flat-record OUT guards, flags, bounds and aliasing'
contains
    subroutine require(ok,what)
        logical,intent(in)::ok
        character(*),intent(in)::what
        if(ok)return
        write(error_unit,'(i0,2a)')trial,': ',what
        if(allocated(d%message))write(error_unit,'(a)')d%message
        stop 1
    end subroutine
end program
