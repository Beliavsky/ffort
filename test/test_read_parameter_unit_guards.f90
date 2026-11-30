! SPDX-License-Identifier: MIT
program test_read_parameter_unit_guards
    use, intrinsic :: iso_fortran_env, only: error_unit
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program, input_unit_t
    implicit none
    character(*), parameter :: nl=new_line('a')
    character(*), parameter :: source='program p'//nl//'implicit none'//nl// &
        'integer,parameter :: cu=20, other=21'//nl//'integer :: value, ios'//nl// &
        'read(unit=cu,fmt=*,iostat=ios)value'//nl//'if(ios/=0.or.value/=37) error stop 1'//nl//'end program'//nl
    type(program_t) :: base, test
    type(diagnostic_t) :: d
    type(input_unit_t) :: inputs(2)
    type(instruction_t) :: control
    integer :: i,pc,root,s,other,n
    n=0;pc=0;other=0
    call parse_subset(source,base,d)
    call require(d%code==0,'valid source parses')
    call verify_frontend(source,base,d)
    call require(d%code==0,'valid source attests')
    do i=1,base%nc
        if(base%code(i)%op==op_read_external)pc=i
    end do
    call require(pc>0,'READ instruction found')
    root=base%code(pc)%a; s=base%expressions(root)%symbol
    do i=1,base%ns
        if(base%symbols(i)%name=='other')other=i
    end do
    call require(other>0,'second parameter found')
    call bind_units()
    call execute_program(base,d,input_units=inputs)
    call require(d%code==0,'valid READ executes')
    call require(inputs(1)%position==4.and.inputs(2)%position==1,'only chosen virtual unit advances')

    do i=1,11
        test=base
        select case(i)
        case(1); test%symbols(s)%constant_value%i=21
        case(2); test%symbols(s)%parameter_ready=.false.
        case(3); test%symbols(s)%initializer_expr=root
        case(4); test%symbols(s)%rank=1
        case(5); test%symbols(s)%scope=1
        case(6); test%symbols(s)%is_optional=.true.
        case(7); test%symbols(s)%is_dummy=.true.
        case(8); test%symbols(s)%constant_value%real_kind=8
        case(9); test%expressions(root)%parenthesized=.true.
        case(10);test%expressions(root)%kind=ex_call
        case(11);test%code(pc)%items(1)=root
        end select
        call require(.not.valid_external_read(test,test%code(pc)),'forged READ metadata rejected')
        call bind_units()
        call execute_program(test,d,input_units=inputs)
        call require(d%code/=0,'execution rejected')
        call require(all(inputs%position==1),'neither unit advanced')
    end do
    test=base
    test%expressions(root)%symbol=other
    call require(valid_external_read(test,test%code(pc)),'alternate declaration structurally valid')
    d=diagnostic_t()
    call verify_frontend(source,test,d)
    call require(d%code/=0,'source attestation rejects substituted binding')
    test=base
    test%expressions(root)%column=test%expressions(root)%column+1
    call require(valid_external_read(test,test%code(pc)),'alternate location structurally valid')
    d=diagnostic_t()
    call verify_frontend(source,test,d)
    call require(d%code/=0,'source attestation rejects substituted occurrence')
    control=base%code(pc)
    deallocate(control%items)
    control%op=op_rewind
    call require(.not.valid_rewind(base,control),'synthetic READ does not admit PARAMETER REWIND')
    control%op=op_backspace
    call require(.not.valid_backspace(base,control),'synthetic READ does not admit PARAMETER BACKSPACE')
    write(error_unit,'(a,i0)')'PASS: named READ unit assertions: ',n
contains
    subroutine bind_units()
        d=diagnostic_t()
        inputs(1)=input_unit_t(unit=20,data='37'//nl//'41'//nl)
        inputs(2)=input_unit_t(unit=21,data='91'//nl)
    end subroutine
    subroutine require(ok,label)
        logical,intent(in)::ok
        character(*),intent(in)::label
        n=n+1
        if(ok)return
        write(error_unit,'(a)')'FAIL: '//label
        if(allocated(d%message))write(error_unit,'(a)')d%message
        error stop 1
    end subroutine
end program
