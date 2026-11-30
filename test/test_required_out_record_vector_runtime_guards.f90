! SPDX-License-Identifier: MIT
program test_required_out_record_vector_runtime_guards
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_runtime, only: execute_program
    implicit none
    character(*),parameter::nl=new_line('a')
    character(*),parameter::src='module m'//nl//'implicit none'//nl//'type leaf'//nl// &
        'integer :: id=8'//nl//'integer :: code'//nl//'end type'//nl//'contains'//nl// &
        'subroutine fill(rows, extra)'//nl//'type(leaf),intent(out)::rows(-2:)'//nl// &
        'integer,intent(out)::extra'//nl//'extra=size(rows)'//nl//'if(size(rows)==0) return'//nl// &
        'rows(-1)%code=91'//nl//'end subroutine'//nl//'end module'//nl// &
        'program p'//nl//'use m'//nl//'implicit none'//nl//'type(leaf),allocatable::vals(:)'//nl// &
        'integer::answer'//nl//'allocate(vals(7:8))'//nl//'vals(8)%id=44'//nl// &
        'call fill(vals,answer)'//nl//'if(answer/=2.or.vals(8)%code/=91) error stop 1'//nl// &
        'if(vals(8)%id/=8.or.lbound(vals,dim=1)/=7) error stop 2'//nl// &
        'deallocate(vals)'//nl//'allocate(vals(7:6))'//nl//'call fill(vals,answer)'//nl// &
        'if(answer/=0.or.size(vals)/=0) error stop 3'//nl//'end program'
    type(program_t)::p,bad
    type(diagnostic_t)::d
    integer::trial,j,pc,formal,a,s,x,field_pc
    trial=0;pc=0;field_pc=0
    call parse_subset(src,p,d)
    call require(d%code==0,'baseline parser')
    do j=1,p%nc
        if(p%code(j)%op==op_call.and.pc==0)pc=j
        if(p%code(j)%scope==1.and.p%code(j)%op==op_assign.and.p%code(j)%component>0)field_pc=j
    end do
    call require(min(pc,field_pc)>0,'call and formal field store identities')
    formal=p%procedures(p%code(pc)%symbol)%args(1);a=p%code(pc)%items(1);s=p%expressions(a)%symbol
    x=p%code(pc)%items(2)
    call require(valid_required_flat_record_out_actual(p,a,formal,0),'distinguish required lane')
    call require(.not.valid_optional_flat_record_out_actual(p,a,formal,0),'optional lane remains separate')
    call execute_program(p,d)
    call require(d%code==0,'runtime baseline keeps defaults and caller bounds')
    do trial=1,10
        bad=p
        select case(trial)
        case(1)
            bad%symbols(formal)%rank=2
        case(2)
            bad%symbols(formal)%upper_bound2=8
        case(3)
            bad%symbols(formal)%is_target=.true.
        case(4)
            bad%symbols(s)%is_target=.true.
        case(5)
            bad%expressions(a)%parenthesized=.true.
        case(6)
            bad%expressions(a)%dims(2)=4
        case(7)
            bad%code(pc)%items(1)=0
        case(8)
            bad%code(field_pc)%b=0
        case(9)
            bad%code(pc)%items(1)=x
        case(10)
            bad%code(pc)%items(2)=a
        end select
        if(trial<=7.or.trial==9) then
            call require(.not.valid_required_flat_record_out_actual(bad,bad%code(pc)%items(1),formal,0), &
                         'invalid reference rejected by shared call proof')
        else if(trial==10)then
            call require(flat_record_matrix_out_actual_conflict(bad,bad%code(pc)%symbol,bad%code(pc)%items), &
                         'same whole caller backing conflicts')
        end if
        d=diagnostic_t()
        call execute_program(bad,d)
        call require(d%code/=0,'runtime rejects malformed association or indexed write')
    end do
    print '(a)','PASS: ten required assumed-shape record vector OUT runtime mutants'
contains
    subroutine require(ok,msg)
        logical,intent(in)::ok
        character(*),intent(in)::msg
        if(ok)return
        write(*,'(a,i0,2a)') 'case ',trial,': ',msg
        if(allocated(d%message))write(*,'(a)')d%message
        stop 1
    end subroutine
end program
