! SPDX-License-Identifier: MIT
program test_do_goto_runtime_guards
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_runtime, only: execute_program
    implicit none
    character(*),parameter :: nl=new_line('a')
    character(*),parameter :: src='program demo'//nl//'implicit none'//nl// &
        'integer::i,j,tally'//nl//'tally=0'//nl//'do i=1,3'//nl//'do j=8,9'//nl// &
        'tally=tally+i'//nl//'if (j==8) goto 10'//nl//'end do'//nl//'10 continue'//nl// &
        'if(j/=8) error stop 21'//nl//'j=17'//nl//'end do'//nl// &
        'if(i/=4.or.tally/=6) error stop 22'//nl//'end program'
    type(program_t) :: p,bad
    type(diagnostic_t) :: d
    integer,allocatable::parents(:)
    integer :: target,transfer,choice,inner,outer,inner_next,outer_next,trial,j
    trial=0;target=0;transfer=0;choice=0
    call parse_subset(src,p,d)
    call require(d%code==0,'baseline parse')
    call require(valid_goto_metadata(p,do_parent=parents),'baseline shared verifier')
    call require(allocated(parents),'DO-origin map')
    do j=1,p%nc
        if(p%code(j)%op==op_goto)transfer=j
        if(p%code(j)%statement_label==10)target=j
        if(choice==0.and.p%code(j)%op==op_branch)choice=j
    end do
    call require(min(target,transfer,choice)>0,'instruction identities')
    inner=parents(transfer)
    call require(inner>0,'innermost DO identity')
    outer=parents(inner)
    call require(outer>0,'outer DO identity')
    call require(parents(target)==outer.and.parents(outer)==0,'prove retained outer DO')
    inner_next=p%code(inner)%target-1
    outer_next=p%code(outer)%target-1
    call execute_program(p,d)
    call require(d%code==0,'baseline retained live outer counter and released inner counter')
    do trial=1,13
        bad=p
        select case(trial)
        case(1)
            bad%code(inner_next)%a=outer
        case(2)
            bad%code(outer)%target=inner_next+1
        case(3)
            bad%code(inner_next)%d=2
        case(4)
            bad%code(inner_next)%lexical_block=1
        case(5)
            bad%code(inner)%symbol=0
        case(6)
            bad%code(transfer)%target=inner_next
        case(7)
            bad%code(transfer)%d=2
        case(8)
            bad%code(target)%lexical_block=1
        case(9)
            bad%code(target)%op=op_return
        case(10)
            bad%code(choice)%target=target
        case(11)
            bad%code(outer_next)%statement_label=10
        case(12)
            bad%code(choice)%op=op_select
        case(13)
            bad%code(target)%goto_label=.false.
        end select
        call require(.not.valid_goto_metadata(bad,do_parent=parents),'shared verifier rejects mutation')
        call require(.not.allocated(parents),'no partial proof returned')
        d=diagnostic_t()
        call execute_program(bad,d)
        call require(d%code/=0,'runtime ingress rejects mutation')
        call require(allocated(d%message),'dedicated diagnosis present')
        call require(index(d%message,'invalid bounded GO TO metadata')>0,'rejected before execution')
    end do
    print '(a)','PASS: thirteen native GO TO / DO geometry and runtime ingress mutations'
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
