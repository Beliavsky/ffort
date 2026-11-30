! SPDX-License-Identifier: MIT
program test_required_scalar_out_forwarding_guards
    use, intrinsic :: iso_fortran_env, only: int64, error_unit
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program
    implicit none
    character(*), parameter :: nl=new_line('a')
    character(*), parameter :: source='module m'//nl//'implicit none'//nl// &
        'type :: stats'//nl//'real(8) :: value, stale, initialized=13.0_8'//nl//'end type'//nl// &
        'contains'//nl//'subroutine fill(a,b)'//nl// &
        'type(stats),optional,intent(out) :: a,b'//nl// &
        'if(.not.present(a).or..not.present(b))error stop 90'//nl// &
        'a%value=7.0_8'//nl//'b%value=8.0_8'//nl//'end subroutine'//nl// &
        'subroutine relay(first,second)'//nl//'type(stats),intent(out) :: first,second'//nl// &
        'first%stale=98.0_8'//nl//'first%initialized=-2.0_8'//nl// &
        'call fill(b=second,a=first)'//nl//'end subroutine'//nl// &
        'end module'//nl//'program p'//nl//'use m'//nl//'implicit none'//nl// &
        'type(stats) :: original, other'//nl//'original%stale=99.0_8'//nl// &
        'call relay(original,other)'//nl// &
        'if(original%value/=7.0_8.or.other%value/=8.0_8)error stop 91'//nl// &
        'if(original%initialized/=13.0_8.or.other%initialized/=13.0_8)error stop 92'//nl// &
        'end program'//nl
    type(program_t) :: p, bad
    type(diagnostic_t) :: d
    integer :: j, k, call_pc, first, second, dest, original_value

    call parse_subset(source,p,d)
    call require(d%code==0,'parser accepts ordinary required scalar forwarding')
    call verify_frontend(source,p,d)
    call require(d%code==0,'independent producer verifies original name and source')
    call execute_program(p,d,max_steps=100000_int64)
    call require(d%code==0,'child OUT remakes defaults and copies defined fields to outer actuals')
    call_pc=0
    original_value=0
    do j=1,p%nc
        if(p%code(j)%op/=op_call.or.p%code(j)%scope==0)cycle
        if(p%procedures(p%code(j)%symbol)%name=='fill')call_pc=j
    end do
    call require(call_pc>0,'locate forwarded ordinary CALL')
    first=p%code(call_pc)%items(1)
    second=p%code(call_pc)%items(2)
    dest=p%procedures(p%code(call_pc)%symbol)%args(1)
    call require(valid_optional_flat_record_out_actual(p,first,dest,p%code(call_pc)%scope), &
                 'the exact first required record is a valid optional actual')
    do j=1,p%ne
        if(p%expressions(j)%kind/=ex_component.or.p%expressions(j)%scope/=0.or.p%expressions(j)%symbol/=1)cycle
        k=p%expressions(j)%left
        if(k<1.or.k>p%ne)cycle
        k=p%expressions(k)%symbol
        if(k<1.or.k>p%ns)cycle
        if(p%symbols(k)%name=='original')original_value=j
    end do
    call require(original_value>0,'locate defined field reference in original source')

    bad=p
    bad%expressions(first)%symbol=bad%expressions(second)%symbol
    call require(valid_optional_flat_record_out_actual(bad,first,dest,p%code(call_pc)%scope), &
                 'alternate outer formal by itself satisfies structural proof')
    d=diagnostic_t()
    call verify_frontend(source,bad,d)
    call require(d%code/=0,'independent source proof rejects same-frame formal substitution')
    d=diagnostic_t()
    call execute_program(bad,d,max_steps=100000_int64)
    call require(d%code==2,'native runtime rejects two writable results for the same outer formal')
    call require(allocated(d%message),'aliased OUT has a diagnostic')
    call require(index(d%message,'overlap')>0,'aliased OUT diagnostic is checked before inner execution')

    bad=p
    bad%expressions(original_value)%symbol=2
    d=diagnostic_t()
    call execute_program(bad,d,max_steps=100000_int64)
    call require(d%code==2,'untouched inner OUT component is invalidated through both returns')
    call require(allocated(d%message),'undefined record field has a diagnostic')
    call require(index(d%message,'uninitialized')>0,'outer preassignment did not resurrect stale field')

    print '(a)','PASS: required scalar OUT forwarding, source evidence, private alias guards and fresh field flags'
contains
    subroutine require(ok,what)
        logical, intent(in) :: ok
        character(*), intent(in) :: what
        if(ok)return
        write(error_unit,'(a)') what
        if(allocated(d%message)) write(error_unit,'(a)') d%message
        error stop 1
    end subroutine
end program
