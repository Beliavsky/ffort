! SPDX-License-Identifier: MIT
program test_module_scalar_read_guards
    use, intrinsic :: iso_fortran_env, only: error_unit
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program,input_unit_t
    implicit none
    character(*),parameter::nl=new_line('a')
    character(*),parameter::source='module m'//nl//'implicit none'//nl// &
        'real(8)::value=2.0_8,alternate=3.0_8'//nl//'end module'//nl// &
        'program p'//nl//'use m,only: value,alternate'//nl//'implicit none'//nl// &
        'integer::iu,ios'//nl//'iu=15'//nl//'read(iu,*,iostat=ios) value'//nl// &
        'if(ios/=0.or.value/=15.25_8.or.alternate/=3.0_8)error stop 7'//nl//'end program'
    type(program_t)::p,bad
    type(diagnostic_t)::d
    type(input_unit_t)::input(1)
    integer::i,pc,target,v,unit,other,u
    i=0
    call parse_subset(source,p,d)
    call expect(d%code==0,'source parser')
    call verify_frontend(source,p,d)
    call expect(d%code==0,'independent producer')
    pc=0;other=0
    do i=1,p%nc
        if(p%code(i)%op==op_read_external)pc=i
    end do
    do i=1,p%ns
        if(p%symbols(i)%name=='alternate')other=i
    end do
    call expect(pc>0.and.other>0,'source identities')
    target=p%code(pc)%items(1);unit=p%code(pc)%a
    v=p%expressions(target)%symbol;u=p%expressions(unit)%symbol
    call expect(valid_external_module_scalar_read(p,p%code(pc)),'specific lane valid')
    input(1)=input_unit_t(unit=15,data='15.25'//nl)
    call execute_program(p,d,input_units=input)
    call expect(d%code==0,'healthy runtime')
    do i=1,15
        bad=p
        select case(i)
        case(1);bad%symbols(v)%is_public=.false.
        case(2);bad%symbols(v)%initializer_expr=0
        case(3);bad%symbols(v)%parameter_ready=.false.
        case(4);bad%symbols(v)%is_target=.true.
        case(5);bad%symbols(v)%is_pointer=.true.
        case(6);bad%use_only(1)=.false.
        case(7);bad%only_names(1,1)='alternate'
        case(8);bad%only_names(2,1)='value'
        case(9);bad%expressions(target)%parenthesized=.true.
        case(10);bad%expressions(target)%left=unit
        case(11);bad%expressions(target)%lexical_block=1
        case(12);bad%symbols(u)%is_target=.true.
        case(13);bad%code(pc)%b=unit
        case(14);bad%code(pc)%items=[target,target]
        case(15);bad%code(pc)%format='(F8.2)'
        end select
        call expect(.not.valid_external_module_scalar_read(bad,bad%code(pc)),'specific mutated gate')
        d=diagnostic_t()
        call verify_frontend(source,bad,d)
        call expect(d%code/=0,'independent mutated gate')
        input(1)=input_unit_t(unit=15,data='15.25'//nl)
        d=diagnostic_t()
        call execute_program(bad,d,input_units=input)
        call expect(d%code/=0,'runtime mutated gate')
        call expect(input(1)%position==1.and..not.input(1)%endfile,'rejected before input')
    end do
    bad=p
    bad%expressions(target)%symbol=other
    call expect(valid_external_module_scalar_read(bad,bad%code(pc)), 'same-module alternate structurally valid')
    d=diagnostic_t()
    call verify_frontend(source,bad,d)
    call expect(d%code/=0,'alternate binding cannot attest source')
    bad=p
    bad%expressions(target)%column=bad%expressions(target)%column+1
    call expect(valid_external_module_scalar_read(bad,bad%code(pc)), 'column structurally valid')
    d=diagnostic_t()
    call verify_frontend(source,bad,d)
    call expect(d%code/=0,'alternate occurrence cannot attest source')
    print '(a)', 'PASS: 15 module scalar READ metadata mutations, 2 independent source mutations'
contains
    subroutine expect(ok,message)
        logical,intent(in)::ok
        character(*),intent(in)::message
        if(ok)return
        write(error_unit,'(a,i0,2a)')'case ',i,': ',message
        if(allocated(d%message))write(error_unit,'(a)')d%message
        stop 1
    end subroutine
end program
