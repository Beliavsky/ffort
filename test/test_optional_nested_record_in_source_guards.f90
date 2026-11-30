! SPDX-License-Identifier: MIT
program test_optional_nested_record_in_source_guards
    use, intrinsic :: iso_fortran_env, only: error_unit
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    implicit none
    character(*),parameter :: nl=new_line('a')
    character(*),parameter :: source='module nested_mod'//nl// &
        'implicit none'//nl//'type :: simple_t'//nl//'integer :: k=3, other'//nl// &
        'end type'//nl//'type :: nested_t'//nl//'type(simple_t) :: a,b'//nl//'end type'//nl// &
        'contains'//nl//'subroutine show(left,right)'//nl//'type(nested_t),optional,intent(in) :: left,right'//nl// &
        'if (present(left)) print "(i0)",left%a%k'//nl// &
        'end subroutine'//nl//'subroutine relay(first,second)'//nl// &
        'type(nested_t),optional,intent(in) :: first,second'//nl//'call show(right=second,left=first)'//nl// &
        'end subroutine'//nl//'end module'//nl// &
        'program demo'//nl//'use nested_mod,only: nested_t,relay'//nl//'implicit none'//nl// &
        'type(nested_t) :: p,q'//nl//'call relay(first=p)'//nl//'call relay()'//nl//'end program'
    type(program_t) :: p,bad
    type(diagnostic_t) :: d
    integer :: trial,pc,omission,relay,actual,forwarded,pres,other,alt,j,callee,lef,rig
    trial=0
    call parse_subset(source,p,d)
    call expect(d%code==0,'independent parser accepts fixture')
    call verify_frontend(source,p,d)
    call expect(d%code==0,'producer accepts original fixture')
    pc=0;omission=0;relay=0;pres=0;other=0;alt=0
    do j=1,p%nc
        if(p%code(j)%op/=op_call)cycle
        if(p%code(j)%scope/=0)then
            relay=j
        else if(any(p%code(j)%items/=0))then
            pc=j
        else
            omission=j
        end if
    end do
    call expect(min(pc,omission,relay)>0,'two outer CALLs and exact forwarded CALL')
    actual=p%code(pc)%items(1)
    forwarded=p%code(relay)%items(1)
    callee=p%code(pc)%symbol
    lef=p%procedures(p%code(relay)%symbol)%args(1)
    rig=p%procedures(p%code(relay)%symbol)%args(2)
    alt=p%procedures(callee)%args(2)
    do j=1,p%ns
        if(trim(p%symbols(j)%name)=='q')other=j
    end do
    do j=1,p%ne
        if(p%expressions(j)%kind/=ex_call.or.trim(p%expressions(j)%op)/='present')cycle
        pres=p%expressions(j)%args(1)
    end do
    call expect(min(actual,forwarded,other,alt,pres)>0,'present, forwarded and alternate actual/formal')
    do trial=1,7
        bad=p
        select case(trial)
        case(1)
            bad%expressions(actual)%symbol=other
        case(2)
            bad%expressions(actual)%column=bad%expressions(actual)%column+1
        case(3)
            bad%expressions(forwarded)%symbol=alt
        case(4)
            bad%expressions(pres)%symbol=rig
        case(5)
            bad%expressions(pres)%column=bad%expressions(pres)%column+1
        case(6)
            bad%code(omission)%items(1)=actual
        case(7)
            bad%expressions(actual)%parenthesized=.true.
        end select
        select case(trial)
        case(1,2,6)
            call expect(valid_optional_nested_record_actual(bad,actual,p%procedures(callee)%args(1),0), &
                'forged outer actual remains structurally admissible')
        case(3)
            call expect(valid_optional_nested_record_actual(bad,forwarded,lef,p%code(relay)%scope), &
                'different readonly forwarding remains structurally admissible')
        case(4,5)
            call expect(valid_optional_nested_record_ref(bad,pres),'different PRESENT remains structurally admissible')
        end select
        d=diagnostic_t()
        call verify_frontend(source,bad,d)
        call expect(d%code/=0,'source producer rejects forged actual/selector identity, omission or grouping')
    end do
    print '(a)','PASS: seven optional nested record INPUT identity, occurrence, forwarding and omission mutations'
contains
    subroutine expect(ok,reason)
        logical,intent(in) :: ok
        character(*),intent(in) :: reason
        if(ok)return
        write(error_unit,'(a,i0,2a)')'case ',trial,': ',reason
        if(allocated(d%message))write(error_unit,'(a)')d%message
        stop 1
    end subroutine expect
end program
