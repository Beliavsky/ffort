! SPDX-License-Identifier: MIT
program test_mixed_record_input_runtime_guards
    use, intrinsic :: iso_fortran_env, only: int64, error_unit
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_runtime, only: execute_program
    implicit none
    character(*),parameter::nl=new_line('a')
    character(*),parameter::source='module sample'//nl//'implicit none'//nl// &
        'type row'//nl//'integer::n=3'//nl//'character(4)::label="one"'//nl// &
        'character(0)::empty'//nl//'end type'//nl//'type outer'//nl// &
        'type(row),allocatable::rows(:)'//nl//'character(4)::name="one"'//nl// &
        'end type'//nl//'contains'//nl// &
        'subroutine use_owner(v)'//nl//'type(outer),intent(in)::v'//nl// &
        'if(v%name/="one")error stop 1'//nl// &
        'if(allocated(v%rows))call use_rows(v%rows)'//nl//'end subroutine'//nl// &
        'subroutine use_rows(v)'//nl//'type(row),intent(in)::v(-1:)'//nl// &
        'if(size(v)==0)return'//nl//'if(v(-1)%n/=3.or.v(-1)%label/="one")error stop 2'//nl// &
        'if(v(-1)%empty/="")error stop 3'//nl//'end subroutine'//nl// &
        'end module'//nl//'program p'//nl//'use sample'//nl//'implicit none'//nl// &
        'type(outer)::z'//nl//'call use_owner(z)'//nl//'allocate(z%rows(0))'//nl// &
        'call use_owner(z)'//nl//'deallocate(z%rows)'//nl//'allocate(z%rows(3:4))'//nl// &
        'call use_owner(z)'//nl//'call use_rows(z%rows)'//nl// &
        'if(z%rows(4)%label/="one")error stop 4'//nl//'end program'
    type(program_t)::p,bad
    type(diagnostic_t)::d
    type(value_t)::scalar_values(1)
    integer::trial,j,callee,forward_call,outer_call,component,record_alloc,selected,outer_formal,rank1_formal
    trial=0;callee=0;forward_call=0;outer_call=0;record_alloc=0;selected=0
    call parse_subset(source,p,d)
    call expect(d%code==0,'parse baseline')
    call execute_program(p,d,max_steps=80000_int64)
    call expect(d%code==0,'working independent owner snapshot, empty and present rebased mixed arrays')
    do j=1,p%nc
        if(p%code(j)%op==op_allocate)record_alloc=j
        if(p%code(j)%op/=op_call)cycle
        if(p%code(j)%scope/=0)forward_call=j
        if(p%procedures(p%code(j)%symbol)%name=='use_owner')outer_call=j
    end do
    call expect(min(forward_call,outer_call,record_alloc)>0,'baseline declaration sites')
    callee=p%code(outer_call)%symbol
    outer_formal=p%procedures(callee)%args(1)
    rank1_formal=p%procedures(p%code(forward_call)%symbol)%args(1)
    component=p%code(forward_call)%items(1)
    do j=1,p%ne
        if(p%expressions(j)%kind==ex_element.and.p%expressions(j)%symbol==rank1_formal)selected=j
    end do
    call expect(selected>0,'mixed selected input element')
    do trial=1,9
        bad=p
        select case(trial)
        case(1);bad%symbols(outer_formal)%dummy_intent=3
        case(2);bad%symbols(outer_formal)%is_optional=.true.
        case(3);bad%symbols(outer_formal)%is_target=.true.
        case(4);bad%symbols(rank1_formal)%dummy_intent=3
        case(5);bad%expressions(component)%character_len=7
        case(6);bad%expressions(component)%parenthesized=.true.
        case(7);bad%code(forward_call)%items(1)=selected
        case(8)
            j=bad%code(record_alloc)%items(2)
            bad%expressions(j)%value%i=150_int64
        case(9)
            scalar_values(1)=value_t(tag=bad%symbols(outer_formal)%typ)
        end select
        d=diagnostic_t()
        if(trial==9)then
            call execute_program(bad,d,procedure_index=callee,argument_values=scalar_values)
        else
            call execute_program(bad,d,max_steps=80000_int64)
        end if
        call expect(d%code==2,'forged intent, ownership, metadata, unscoped native ingress or expanded snapshot cap denied')
        if(trial==8)call expect(index(d%message,'argument staging limit')>0,'expanded layout exceeds argument budget')
        if(trial==9)call expect(index(d%message,'private caller binding')>0,'caller provenance rejected')
    end do
    print '(a)','PASS: nine scoped mixed-record input runtime guards'
contains
    subroutine expect(passed,reason)
        logical,intent(in)::passed
        character(*),intent(in)::reason
        if(passed)return
        write(error_unit,'(i0,2a)')trial,': ',reason
        if(allocated(d%message))write(error_unit,'(a)')d%message
        stop 1
    end subroutine
end program
