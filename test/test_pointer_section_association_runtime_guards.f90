! SPDX-License-Identifier: MIT
program test_pointer_section_association_runtime_guards
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_runtime, only: execute_program
    implicit none
    character(*),parameter::nl=new_line('a')
    character(*),parameter::src='program demo'//nl//'implicit none'//nl// &
        'integer,target::owner(-3:6),other(2)'//nl//'integer,pointer::view(:),child(:)'//nl// &
        'owner=8'//nl//'other=5'//nl//'view=>owner(6:-2:-2)'//nl// &
        'child=>view(2:4:2)'//nl//'view=>other'//nl//'nullify(view)'//nl// &
        'child=25'//nl//'if(owner(4)/=25.or.owner(0)/=25.or.owner(2)/=8) error stop 31'//nl// &
        'if(lbound(child,1)/=1.or.ubound(child,1)/=2) error stop 32'//nl//'end'
    type(program_t)::p,bad
    type(diagnostic_t)::d
    integer::pc,root,parent,trial,previous,j
    trial=0;pc=0;previous=0
    call parse_subset(src,p,d)
    call require(d%code==0,'baseline parser')
    do j=1,p%nc
        if(valid_pointer_section_association(p,p%code(j)))then
            pc=j
            exit
        end if
        if(p%code(j)%op==op_pointer_assign)previous=j
    end do
    call require(min(pc,previous)>0,'baseline association positions')
    root=p%code(pc)%a;parent=p%expressions(root)%symbol
    call execute_program(p,d)
    call require(d%code==0,'child directly aliases original and preserves bounds')
    do trial=1,10
        bad=p
        select case(trial)
        case(1)
            bad%expressions(root)%rank=2
        case(2)
            bad%expressions(root)%triplet(2)=.true.
        case(3)
            bad%expressions(root)%right=root
        case(4)
            bad%expressions(root)%parenthesized=.true.
        case(5)
            bad%expressions(root)%extent=2
        case(6)
            bad%code(pc)%b=1
        case(7)
            bad%code(pc)%lexical_block=1
        case(8)
            bad%symbols(parent)%is_saved=.true.
        case(9)
            bad%code(pc)%scope=1
        case(10)
            ! A canonical section can still face undefined pointer status.
            bad%code(previous)=instruction_t(op=op_continue,line=7,column=1)
        end select
        if(trial<10)then
            call require(.not.valid_pointer_section_association(bad,bad%code(pc)),'shared subsection verifier rejects malformed metadata')
        else
            call require(valid_pointer_section_association(bad,bad%code(pc)),'undefined live status does not change static metadata')
        end if
        d=diagnostic_t()
        call execute_program(bad,d)
        call require(d%code==2,'independent runtime rejects malformed or undefined view')
    end do
    print '(a)','PASS: nine malformed subsection descriptors and one undefined source view'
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
