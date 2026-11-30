! SPDX-License-Identifier: MIT
program test_inquire_file_element_guards
    use, intrinsic :: iso_fortran_env, only: error_unit
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program, io_registry_t, input_resource_t, initialize_io_registry
    implicit none
    character(*),parameter::nl=new_line('a')
    character(*),parameter::source='program p'//nl// &
        'implicit none'//nl// &
        'character(8)::filename(2),alternate(2)'//nl// &
        'integer::idx,other_idx,rc'//nl// &
        'logical::found'//nl// &
        'idx=2'//nl//'other_idx=2'//nl// &
        'filename(1)="beta"'//nl//'filename(2)="alpha"'//nl//'alternate(2)="alpha"'//nl// &
        'inquire(exist=found,file=filename(idx),iostat=rc)'//nl// &
        'if(.not.found.or.rc/=0)error stop 1'//nl//'end program'
    type(program_t)::p,bad
    type(diagnostic_t)::d
    type(io_registry_t)::registry
    type(input_resource_t)::resources(1)
    integer::i,j,pc,root,sub,owner,v,other,alternate
    i=0;pc=0;other=0;alternate=0
    resources(1)%name='alpha';resources(1)%data='input'//nl
    call initialize_io_registry(registry,d,resources=resources)
    call expect(d%code==0,'known virtual input')
    call parse_subset(source,p,d)
    call expect(d%code==0,'source parser')
    call verify_frontend(source,p,d)
    call expect(d%code==0,'independent producer')
    do j=1,p%nc
        if(p%code(j)%op==op_inquire_exist)pc=j
    end do
    do j=1,p%ns
        if(p%symbols(j)%name=='other_idx')other=j
        if(p%symbols(j)%name=='alternate')alternate=j
    end do
    call expect(pc>0.and.other>0.and.alternate>0,'source identities')
    root=p%code(pc)%a;sub=p%expressions(root)%left
    owner=p%expressions(root)%symbol;v=p%expressions(sub)%symbol
    call execute_program(p,d,io_registry=registry)
    call expect(d%code==0,'healthy runtime')
    do i=1,12
        bad=p
        select case(i)
        case(1);bad%expressions(root)%left=root
        case(2);bad%expressions(root)%right=sub
        case(3);bad%expressions(root)%character_len=4
        case(4);bad%symbols(owner)%is_optional=.true.
        case(5);bad%symbols(owner)%is_target=.true.
        case(6);bad%expressions(root)%parenthesized=.true.
        case(7);bad%expressions(root)%lexical_block=1
        case(8);bad%code(pc)%c=sub
        case(9);bad%symbols(v)%is_saved=.true.
        case(10);bad%expressions(sub)%scope=1
        case(11);bad%symbols(owner)%upper_bound3=3
        case(12);bad%code(pc)%end_expr=sub
        end select
        call expect(.not.valid_registry_inquire(bad,bad%code(pc)),'structural mutation denied')
        d=diagnostic_t()
        call verify_frontend(source,bad,d)
        call expect(d%code/=0,'adapter mutation denied')
        d=diagnostic_t()
        call execute_program(bad,d,io_registry=registry)
        call expect(d%code/=0,'runtime mutation denied')
    end do
    do i=13,15
        bad=p
        select case(i)
        case(13);bad%expressions(sub)%symbol=other
        case(14);bad%expressions(root)%symbol=alternate
        case(15);bad%expressions(sub)%column=bad%expressions(sub)%column+1
        end select
        call expect(valid_registry_inquire(bad,bad%code(pc)),'alternate structurally valid')
        d=diagnostic_t()
        call verify_frontend(source,bad,d)
        call expect(d%code/=0,'alternate source occurrence denied')
    end do
    print '(a)','PASS: 12 FILE/EXIST structural and runtime mutations, three independent source mutations'
contains
    subroutine expect(ok,description)
        logical,intent(in)::ok
        character(*),intent(in)::description
        if(ok)return
        write(error_unit,'(a,i0,2a)')'case ',i,': ',description
        if(allocated(d%message))write(error_unit,'(a)')d%message
        stop 1
    end subroutine
end program
