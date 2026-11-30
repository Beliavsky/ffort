! SPDX-License-Identifier: MIT
program test_numeric_dummy_scatter_runtime_guards
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program
    implicit none
    character(*),parameter::nl=new_line('a')
    character(*),parameter::source='module m'//nl//'implicit none'//nl//'contains'//nl// &
        'subroutine scatter(x,k)'//nl//'integer,intent(inout)::x(-1:)'//nl// &
        'integer,intent(in)::k(:)'//nl//'x(k)=x(-1:0)'//nl//'end subroutine'//nl//'end module'//nl// &
        'program p'//nl//'use m'//nl//'implicit none'//nl//'integer :: values(4)'//nl// &
        'values=[10,20,30,40]'//nl//'call scatter(values,[0,-1])'//nl// &
        'if(any(values/=[20,10,30,40])) error stop 1'//nl//'end program'
    integer,parameter::insert_optional=index(source,'integer,intent(inout)::x')
    character(*),parameter::optional_source=source(:insert_optional-1)// &
        'integer,intent(inout),optional::x'//source(insert_optional+len('integer,intent(inout)::x'):)
    type(program_t)::prog,bad
    type(diagnostic_t)::d
    integer::pc,j,s,sub,trial
    trial=0;pc=0
    call parse_subset(source,prog,d)
    call expect(d%code==0,'baseline source parses')
    do j=1,prog%nc
        associate(ins=>prog%code(j))
        if(ins%op/=op_assign.or.ins%c<1.or.ins%c>prog%ne)cycle
        if(prog%expressions(ins%c)%kind==ex_gather_rows)pc=j
        end associate
    end do
    call expect(pc>0,'scatter instruction found')
    s=prog%code(pc)%symbol
    sub=prog%code(pc)%scope
    call expect(valid_numeric_scatter(prog,prog%code(pc)),'owned dummy proof')
    call execute_program(prog,d)
    call expect(d%code==0,'self-overlap uses original RHS and nonunit dummy remapping')
    do trial=1,6
        bad=prog
        d=diagnostic_t()
        select case(trial)
        case(1)
            bad%symbols(s)%dummy_intent=1
        case(2)
            bad%symbols(s)%is_optional=.true.
            bad%symbols(s)%assumed_shape=.false.
        case(3)
            bad%symbols(s)%is_target=.true.
        case(4)
            bad%symbols(s)%upper_bound=bad%symbols(s)%lower_bound
        case(5)
            bad%symbols(s)%lower_expr=0
        case(6)
            bad%procedures(sub)%args(2)=s
        end select
        call expect(.not.valid_numeric_scatter(bad,bad%code(pc)),'malformed or read-only dummy fails shared proof')
        ! Shape/type/intent restrictions are checked before addressing cells.
        d=diagnostic_t()
        call execute_program(bad,d)
        call expect(d%code/=0,'runtime rejects forged dummy')
    end do
    trial=7
    bad=prog
    bad%symbols(s)%is_optional=.true.
    d=diagnostic_t()
    call expect(valid_numeric_scatter(bad,bad%code(pc)),'valid optional IR shape is no longer rejected generically')
    call verify_frontend(source,bad,d)
    call expect(d%code/=0,'OPTIONAL descriptor without source keyword fails independent source verification')
    trial=8
    d=diagnostic_t()
    call parse_subset(optional_source,bad,d)
    call expect(d%code==0,'actual optional source parses')
    call verify_frontend(optional_source,bad,d)
    call expect(d%code==0,'matching optional formal passes independent source verification')
    call expect(bad%symbols(s)%is_optional.and.valid_numeric_scatter(bad,bad%code(pc)), &
        'present optional source has a supported private writable binding')
    call execute_program(bad,d)
    call expect(d%code==0,'present optional scatter also preserves overlap and nonunit remap')
    print '(a)','PASS: private required and optional numeric dummy scatter plus seven forged destination guards'
contains
    subroutine expect(ok,why)
        logical,intent(in)::ok
        character(*),intent(in)::why
        if(ok)return
        write(*,'(a,i0,2a)')'case ',trial,': ',why
        if(allocated(d%message))write(*,'(a)')d%message
        error stop 1
    end subroutine
end program
