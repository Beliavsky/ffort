program test_command_value_element
    use, intrinsic :: iso_fortran_env, only: error_unit
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program,program_argument_t
    implicit none
    character(*),parameter::nl=new_line('a')
    character(*),parameter::source='program p'//nl//'implicit none'//nl// &
        'character(4)::a(2)'//nl//'integer::i,n,ios'//nl// &
        "a='keep'; i=2; ios=8"//nl//'if(i/=2.or.ios/=8)error stop 1'//nl// &
        'call get_command_argument(1,a(i),n,ios)'//nl// &
        "if(a(1)/='keep'.or.a(2)/='word'.or.n/=5.or.ios/=-1)error stop 2"//nl//'end program p'//nl
    type(program_t)::p,q
    type(diagnostic_t)::d
    type(program_argument_t)::arguments(1)
    integer::pc,element,selector,s,status,earlier,j,checks
    checks=0;pc=0
    arguments(1)%text='words'
    call parse_subset(source,p,d)
    call expect(d%code==0,'parse unchanged fixture')
    call verify_frontend(source,p,d)
    call expect(d%code==0,'attest unchanged fixture')
    do j=1,p%nc
        if(p%code(j)%op==op_process_query)pc=j
    end do
    call expect(pc>0,'locate process inquiry')
    element=p%code(pc)%items(2)
    s=p%expressions(element)%symbol
    selector=p%expressions(element)%left
    status=p%expressions(p%code(pc)%items(4))%symbol
    earlier=0
    do j=1,selector-1
        if(p%expressions(j)%kind==ex_variable.and.p%expressions(j)%symbol==p%expressions(selector)%symbol)earlier=j
    end do
    call expect(earlier>0,'locate earlier same-name occurrence')
    call expect(valid_process_query(p,p%code(pc)),'canonical element metadata')
    call execute_program(p,d,arguments=arguments)
    call expect(d%code==0,'execute fixed element query and verify untouched neighbor')

    q=p;q%symbols(s)%is_target=.true.
    call reject_both('forged TARGET on owned CHARACTER')
    q=p;q%expressions(selector)%symbol=status
    call reject_both('forged STATUS/selector alias')
    q=p;q%code(pc)%items(3)=q%code(pc)%items(4)
    call reject_both('forged duplicate INTEGER outputs')
    q=p;q%expressions(q%code(pc)%items(1))%kind=ex_user_call
    call reject_both('forged effectful NUMBER expression')
    q=p;q%expressions(element)%left=earlier
    call expect(valid_process_query(q,q%code(pc)),'same symbol substitution is structurally plausible')
    d=diagnostic_t();call verify_frontend(source,q,d)
    call expect(d%code/=0,'same selector name from an earlier source occurrence is rejected')
    write(*,'(a,i0)') 'command argument element guard checks: ',checks
contains
    subroutine reject_both(label)
        character(*),intent(in)::label
        call expect(.not.valid_process_query(q,q%code(pc)),label//' structural proof')
        d=diagnostic_t();call verify_frontend(source,q,d)
        call expect(d%code/=0,label//' independent source proof')
        d=diagnostic_t();call execute_program(q,d,arguments=arguments)
        call expect(d%code==2,label//' raw runtime rejection')
    end subroutine reject_both
    subroutine expect(ok,label)
        logical,intent(in)::ok
        character(*),intent(in)::label
        checks=checks+1
        if(ok)return
        write(error_unit,'(a)')label
        if(allocated(d%message))write(error_unit,'(a)')d%message
        error stop 1
    end subroutine expect
end program test_command_value_element
