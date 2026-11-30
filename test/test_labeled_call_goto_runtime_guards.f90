! SPDX-License-Identifier: MIT
program test_labeled_call_goto_runtime_guards
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_runtime, only: execute_program
    implicit none
    character(*),parameter :: nl=new_line('a')
    character(*),parameter :: src='module helpers'//nl//'implicit none'//nl//'contains'//nl// &
        'subroutine add(x)'//nl//'integer,intent(inout)::x'//nl//'x=x+1'//nl//'end subroutine'//nl// &
        'end module'//nl//'program demo'//nl//'use helpers,only:add'//nl//'implicit none'//nl// &
        'integer::x'//nl//'x=0'//nl//'goto 10'//nl//'x=-1'//nl//'10 call add(x)'//nl// &
        'if(x<3) goto 10'//nl//'if(x/=3) error stop 17'//nl//'end program'
    type(program_t) :: p,bad
    type(diagnostic_t) :: d
    integer :: pc,callee,actual,trial,j,transfer
    trial=0;pc=0;transfer=0
    call parse_subset(src,p,d)
    call require(d%code==0,'baseline parsed')
    do j=1,p%nc
        if(p%code(j)%op==op_call.and.p%code(j)%goto_label)pc=j
        if(p%code(j)%op==op_goto)transfer=j
    end do
    call require(min(pc,transfer)>0,'baseline instruction identities')
    callee=p%code(pc)%symbol;actual=p%code(pc)%items(1)
    call require(valid_goto_metadata(p),'baseline control metadata')
    call execute_program(p,d)
    call require(d%code==0,'baseline runtime invokes and commits when reached')
    do trial=1,12
        bad=p
        select case(trial)
        case(1)
            bad%code(pc)%generic_id=1
        case(2)
            bad%code(pc)%bound_type=1
        case(3)
            bad%procedures(callee)%is_elemental=.true.
        case(4)
            bad%procedures(callee)%is_subroutine=.false.
        case(5)
            deallocate(bad%code(pc)%items)
        case(6)
            bad%code(pc)%items(1)=0
        case(7)
            bad%code(pc)%items(1)=bad%ne+1
        case(8)
            bad%expressions(actual)%scope=callee
        case(9)
            bad%code(pc)%err_target=pc+1
        case(10)
            bad%code(pc)%lexical_block=1
        case(11)
            bad%code(transfer)%target=pc+1
        case(12)
            bad%code(pc)%goto_label=.false.
        end select
        call require(.not.valid_goto_metadata(bad),'shared verifier rejects mutation')
        d=diagnostic_t()
        call execute_program(bad,d)
        call require(d%code/=0,'runtime rejects before execution')
    end do
    print '(a)','PASS: twelve labeled CALL runtime ingress mutations'
contains
    subroutine require(ok,reason)
        logical,intent(in)::ok
        character(*),intent(in)::reason
        if(ok)return
        write(*,'(a,i0,2a)')'case ',trial,': ',reason
        if(allocated(d%message))write(*,'(a)')d%message
        stop 1
    end subroutine
end program
