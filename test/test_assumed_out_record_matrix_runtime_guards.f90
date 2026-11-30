! SPDX-License-Identifier: MIT
program test_assumed_out_record_matrix_runtime_guards
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_runtime, only: execute_program
    implicit none
    character(*),parameter::nl=new_line('a')
    character(*),parameter::src='module m'//nl//'implicit none'//nl//'type leaf'//nl// &
        'integer :: id=8'//nl//'integer :: code'//nl//'end type'//nl//'contains'//nl// &
        'subroutine fill(rows, extra)'//nl//'type(leaf),intent(out)::rows(-2:,4:)'//nl// &
        'integer,intent(out)::extra'//nl//'extra=size(rows,2)'//nl//'if(size(rows)==0) return'//nl// &
        'rows(-1,4)%code=91'//nl//'end subroutine'//nl//'end module'//nl// &
        'program p'//nl//'use m'//nl//'implicit none'//nl//'type(leaf),allocatable::vals(:,:)'//nl// &
        'integer::answer'//nl//'allocate(vals(7:8,-4:-1))'//nl//'vals(8,-4)%id=44'//nl// &
        'call fill(vals,answer)'//nl//'if(answer/=4.or.vals(8,-4)%code/=91) error stop 1'//nl// &
        'if(vals(8,-4)%id/=8.or.lbound(vals,dim=1)/=7) error stop 2'//nl// &
        'deallocate(vals)'//nl//'allocate(vals(7:6,-4:-1))'//nl//'call fill(vals,answer)'//nl// &
        'if(answer/=4.or.size(vals)/=0) error stop 3'//nl//'end program'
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
    call execute_program(p,d)
    call require(d%code==0,'runtime baseline remaps nonunit and allocated-empty shape and preserves defaults')
    do trial=1,10
        bad=p
        select case(trial)
        case(1)
            bad%symbols(formal)%is_optional=.true.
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
            bad%code(field_pc)%d=0
        case(9)
            bad%code(pc)%items(1)=x
        case(10)
            bad%code(pc)%items(2)=a
        end select
        if(trial<=7.or.trial==9) then
            call require(.not.valid_flat_record_matrix_assumed_out_actual(bad,bad%code(pc)%items(1),formal,0), &
                         'invalid reference rejected by shared call proof')
        else if(trial==8)then
            call require(.not.valid_flat_record_matrix_field_assignment(bad,bad%code(field_pc)), &
                         'broken second subscript rejected by field proof')
        else
            call require(flat_record_matrix_out_actual_conflict(bad,bad%code(pc)%symbol,bad%code(pc)%items), &
                         'same whole caller backing conflicts')
        end if
        d=diagnostic_t()
        call execute_program(bad,d)
        call require(d%code/=0,'runtime rejects forged metadata')
    end do
    print '(a)','PASS: ten required assumed-shape record matrix OUT runtime mutants'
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
