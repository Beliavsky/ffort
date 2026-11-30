! SPDX-License-Identifier: MIT
program test_component_element_actual_guards
    use, intrinsic :: iso_fortran_env, only: int64
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program
    implicit none
    character(*), parameter :: nl = new_line('a')
    character(*), parameter :: source = &
        'module m'//nl//'implicit none'//nl//'type :: rec'//nl// &
        'character(5), allocatable :: names(:), other(:)'//nl// &
        'real(8), allocatable :: values(:)'//nl//'end type'//nl//'contains'//nl// &
        'integer function inspect(c,r) result(answer)'//nl// &
        'character(*), intent(in) :: c'//nl//'real(8), intent(in) :: r'//nl// &
        'answer = len(c)'//nl//'if (trim(c) /= "test" .or. r /= 3.5_8) answer = -1'//nl// &
        'end function'//nl//'integer function via_dummy(owner) result(answer)'//nl// &
        'type(rec), intent(in) :: owner'//nl//'integer :: i'//nl//'i=1'//nl// &
        'answer = inspect(owner%names(i),owner%values(i))'//nl//'end function'//nl// &
        'end module'//nl//'program p'//nl//'use m'//nl//'implicit none'//nl// &
        'type(rec) :: row'//nl//'integer :: answer'//nl// &
        'allocate(row%names(1:2),row%other(1:2),row%values(1:2))'//nl// &
        'row%names(1) = "test"'//nl//'row%other(1) = "test"'//nl//'row%values(1) = 3.5_8'//nl// &
        'answer = via_dummy(row)'//nl//'if (answer /= 5) error stop 1'//nl//'end program'
    integer :: k, call_root, text_actual, real_actual, text_field, owner, ix, md, rd, trial
    type(program_t) :: baseline, q
    type(diagnostic_t) :: d
    trial=0
    call parse_subset(source,baseline,d)
    call expect(d%code==0,'source parses')
    call verify_frontend(source,baseline,d)
    call expect(d%code==0,'source verifies')
    call execute_program(baseline,d,max_steps=10000_int64)
    call expect(d%code==0,'runtime evaluates actuals and preserves CHARACTER length')
    call_root=0
    do k=1,baseline%ne
        if(baseline%expressions(k)%kind/=ex_user_call)cycle
        if(baseline%procedures(baseline%expressions(k)%symbol)%name=='inspect')call_root=k
    end do
    call expect(call_root>0,'find nested component-element call')
    text_actual=baseline%expressions(call_root)%args(1)
    real_actual=baseline%expressions(call_root)%args(2)
    text_field=baseline%expressions(text_actual)%left
    ix=baseline%expressions(text_actual)%right
    owner=baseline%expressions(baseline%expressions(text_field)%left)%symbol
    md=baseline%procedures(baseline%expressions(call_root)%symbol)%args(1)
    rd=baseline%procedures(baseline%expressions(call_root)%symbol)%args(2)
    call expect(baseline%expressions(text_actual)%kind==ex_component_element.and. &
                baseline%expressions(real_actual)%kind==ex_component_element,'find both component-element actuals')
    call expect(valid_component_element_actual(baseline,text_actual,md,baseline%expressions(call_root)%scope), &
                'character component-element proof')
    call expect(valid_component_element_actual(baseline,real_actual,rd,baseline%expressions(call_root)%scope), &
                'real component-element proof')
    do trial=1,14
        q=baseline
        select case(trial)
        case(1); q%symbols(md)%is_optional=.true.
        case(2); q%symbols(rd)%is_target=.true.
        case(3); q%symbols(md)%is_allocatable=.true.
        case(4); q%symbols(rd)%is_pointer=.true.
        case(5); q%symbols(owner)%is_optional=.true.
        case(6); q%symbols(owner)%is_target=.true.
        case(7); q%expressions(text_actual)%right=text_actual
        case(8); q%expressions(ix)%scope=0
        case(9); q%expressions(text_actual)%third=ix
        case(10); q%expressions(text_actual)%real_kind=8
        case(11); q%expressions(real_actual)%rank=1
        case(12); q%expressions(text_field)%left=text_field
        case(13); q%expressions(text_field)%symbol=2 ! Valid storage, wrong source field.
        case(14); q%expressions(text_actual)%column=q%expressions(text_actual)%column+1
        end select
        d=diagnostic_t();call verify_frontend(source,q,d)
        call expect(d%code/=0,'reject forged call or source occurrence')
        if(trial>=13)cycle  ! These two change source identity, not executable metadata.
        d=diagnostic_t();call execute_program(q,d,max_steps=10000_int64)
        call expect(d%code==2,'runtime independently rejects unsafe call metadata')
    end do
    print '(a)', 'PASS: component-element actual baseline plus 14 adapter and 12 runtime rejection checks'
contains
    subroutine expect(ok, label)
        logical, intent(in) :: ok
        character(*), intent(in) :: label
        if(ok)return
        print *, trial, label
        if(allocated(d%message))print *,d%message
        error stop 1
    end subroutine
end program
