! SPDX-License-Identifier: MIT
program test_required_to_optional_record_out_guards
    use fi_ir, only: program_t,diagnostic_t,op_call,valid_optional_flat_record_out_actual, &
        valid_required_flat_record_out_dummy
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    implicit none
    character,parameter::nl=achar(10)
    character(*),parameter::source= &
        'module fit_mod'//nl// &
        'implicit none'//nl// &
        'type stats'//nl// &
        'real(8) :: rmse'//nl// &
        'end type'//nl// &
        'contains'//nl// &
        'subroutine regress_type(rstat)'//nl// &
        'type(stats), optional, intent(out) :: rstat'//nl// &
        'if (present(rstat)) rstat%rmse=1.25_8'//nl// &
        'end subroutine'//nl// &
        'subroutine regress_type_poly(rstat)'//nl// &
        'type(stats), intent(out) :: rstat'//nl// &
        'call regress_type(rstat=rstat)'//nl// &
        'end subroutine'//nl// &
        'end module'//nl// &
        'program p'//nl// &
        'use fit_mod, only: stats, regress_type_poly'//nl// &
        'type(stats) :: obs'//nl// &
        'call regress_type_poly(obs)'//nl// &
        'end program'//nl
    type(program_t)::p,q
    type(diagnostic_t)::d
    integer::j,pc,index,dummy,scope,s,mode,f

    call parse_subset(source,p,d)
    call expect(d%code==0,'parse')
    call verify_frontend(source,p,d)
    call expect(d%code==0,'independent source verification')
    pc=0
    do j=1,p%nc
        if(p%code(j)%op/=op_call.or.p%code(j)%scope==0)cycle
        if(p%procedures(p%code(j)%symbol)%name=='regress_type')pc=j
    end do
    call expect(pc/=0,'forward operation found')
    f=p%code(pc)%symbol;scope=p%code(pc)%scope
    index=p%code(pc)%items(1);dummy=p%procedures(f)%args(1);s=p%expressions(index)%symbol
    call expect(valid_optional_flat_record_out_actual(p,index,dummy,scope),'required OUT actual proof')
    call expect(.not.valid_required_flat_record_out_dummy(p,s),'retain separate required OUT array branch')

    do mode=1,5
        q=p
        select case(mode)
        case(1)
            q%symbols(s)%dummy_intent=1
        case(2)
            q%expressions(index)%parenthesized=.true.
        case(3)
            q%symbols(s)%is_target=.true.
        case(4)
            q%symbols(s)%assumed_size=.true.
        case(5)
            q%expressions(index)%lexical_block=1
        end select
        call expect(.not.valid_optional_flat_record_out_actual(q,index,dummy,scope),'reject invalid forwarding proof')
    end do

    q=p
    q%expressions(index)%column=q%expressions(index)%column+1
    call expect(valid_optional_flat_record_out_actual(q,index,dummy,scope),'untrusted proof coordinate is structurally legal')
    call verify_frontend(source,q,d)
    call expect(d%code/=0,'reject forged source occurrence')
    print '(a)', 'PASS: required-to-optional scalar OUT and six guards'
contains
    subroutine expect(ok,message)
        logical,intent(in)::ok
        character(*),intent(in)::message
        if(ok)return
        print '(a)',message
        if(allocated(d%message))print '(a)',d%message
        error stop 1
    end subroutine
end program
