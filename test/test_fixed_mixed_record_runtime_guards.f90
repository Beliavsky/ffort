! SPDX-License-Identifier: MIT
program test_fixed_mixed_record_runtime_guards
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_runtime, only: execute_program
    implicit none
    character(*),parameter::nl=new_line('a')
    character(*),parameter::src='module m'//nl//'implicit none'//nl//'type :: cell'//nl// &
        'integer :: n=8'//nl//'character(5) :: title="seed"'//nl//'end type'//nl//'contains'//nl// &
        'subroutine exercise(k)'//nl//'integer,intent(in)::k'//nl//'type(cell)::items(-1:k),tmp'//nl// &
        'if(size(items)==0) return'//nl//'items(-1)=cell(23)'//nl//'tmp%title="stored"'//nl//'items(0)=tmp'//nl// &
        'if(items(-1)%n/=23.or.items(-1)%title/="seed") error stop 10'//nl// &
        'if(items(0)%n/=8.or.items(0)%title/="store") error stop 11'//nl// &
        'call examine(items)'//nl//'end subroutine'//nl// &
        'subroutine examine(values)'//nl//'type(cell),intent(in)::values(:)'//nl// &
        'if(size(values)/=2.or.values(1)%n/=23.or.values(2)%title/="store") error stop 12'//nl// &
        'end subroutine'//nl//'end module'//nl//'program p'//nl//'use m'//nl//'implicit none'//nl// &
        'call exercise(-2)'//nl//'call exercise(0)'//nl//'end program'
    type(program_t)::p,bad
    type(diagnostic_t)::d
    integer::trial,j,pc,base,owner,dummy,root,actual,first_arg,call_pc,lower_root
    trial=0;pc=0;call_pc=0
    call parse_subset(src,p,d)
    call require(d%code==0,'baseline honest source')
    do j=1,p%nc
        if(valid_mixed_record_vector_element_assignment(p,p%code(j)))then
            if(pc==0)pc=j
        end if
        if(p%code(j)%op==op_call.and.p%code(j)%scope==1)call_pc=j
    end do
    call require(min(pc,call_pc)>0,'assignment and read-only call identities')
    base=p%code(pc)%symbol;owner=p%code(pc)%scope;root=p%code(pc)%a
    first_arg=p%expressions(root)%args(1);lower_root=p%symbols(base)%lower_expr
    actual=p%code(call_pc)%items(1);dummy=p%procedures(p%code(call_pc)%symbol)%args(1)
    call require(valid_local_fixed_mixed_record_vector(p,base,owner),'automatic owner')
    call require(valid_assumed_shape_record_actual(p,actual,dummy,owner),'read-only snapshot proof')
    call execute_program(p,d)
    call require(d%code==0,'execution and defaults/copy/zero')
    do trial=1,10
        bad=p
        select case(trial)
        case(1)
            bad%symbols(base)%is_target=.true.
        case(2)
            bad%symbols(base)%lower_bound=-3
        case(3)
            bad%symbols(base)%upper_expr=lower_root
        case(4)
            bad%symbols(base)%upper_bound=4
        case(5)
            bad%code(pc)%b=0
        case(6)
            bad%code(pc)%b=bad%code(pc)%a
        case(7)
            bad%expressions(root)%args(1)=root
        case(8)
            bad%expressions(first_arg)%scope=0
        case(9)
            bad%expressions(actual)%extent=2
        case(10)
            bad%symbols(dummy)%dummy_intent=3
        end select
        if(trial<=4)then
            call require(.not.valid_local_fixed_mixed_record_vector(bad,base,owner),'invalid local shape, ownership or bound metadata')
        else if(trial<=8)then
            call require(.not.valid_mixed_record_vector_element_assignment(bad,bad%code(pc)),'invalid element assignment metadata')
        else
            call require(.not.valid_assumed_shape_record_actual(bad,actual,dummy,owner),'invalid read-only snapshot actual')
        end if
        d=diagnostic_t()
        call execute_program(bad,d)
        call require(d%code/=0,'runtime rejects invalid metadata')
    end do
    print '(a)','PASS: ten fixed/automatic mixed-record declaration, element and argument runtime mutations'
contains
    subroutine require(ok,detail)
        logical,intent(in)::ok
        character(*),intent(in)::detail
        if(ok)return
        write(*,'(a,i0,2a)')'case ',trial,': ',detail
        if(allocated(d%message))write(*,'(a)')d%message
        stop 1
    end subroutine
end program
