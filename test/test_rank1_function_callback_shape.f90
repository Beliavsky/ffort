! SPDX-License-Identifier: MIT
program test_rank1_function_callback_shape
    use fi_ir
    use fi_parser, only: parse_subset
    implicit none
    character(*), parameter :: nl = new_line('a')
    character(*), parameter :: src = 'module relay_api'//nl// &
        'implicit none'//nl//'interface'//nl//'subroutine relay(x,callback)'//nl// &
        'real, intent(in), dimension(:) :: x'//nl//'interface'//nl//'function callback(y)'//nl// &
        'real, intent(in), dimension(:) :: y'//nl//'real, dimension(size(y)) :: callback'//nl// &
        'end function'//nl//'end interface'//nl//'end subroutine'//nl//'end interface'//nl//'end module'//nl// &
        'program probe'//nl//'implicit none'//nl//'end program'//nl// &
        'function whole(x)'//nl//'implicit none'//nl//'real, intent(in), dimension(:) :: x'//nl// &
        'real, dimension(size(x)) :: whole'//nl//'whole = x + sum(x)'//nl//'end function'
    type(program_t) :: p, bad
    type(module_external_interface_t) :: row, other
    type(diagnostic_t) :: diag
    integer :: f, r, d, s, slot, case_id
    call parse_subset(src,p,diag)
    call expect(diag%code==0,'parse')
    slot=module_external_interface_slot(p,1,'relay')
    call expect(slot>0,'find contained callback prototype')
    row=module_external_callback_view(p%module_external_interfaces(slot),1)
    call expect(rank1_real_function_callback_prototype(row),'recognize precise callback prototype')
    do case_id=1,4
        other=row
        select case(case_id)
        case(1)
            other%extent_words(1,1,module_external_result_slot)=3
        case(2)
            other%kinds(module_external_result_slot)=8
        case(3)
            other%attributes(1)=1
        case(4)
            other%intents(1)=3
        end select
        call expect(.not.rank1_real_function_callback_prototype(other),'reject forged prototype')
    end do
    do f=1,p%np
        if(p%procedures(f)%name=='whole')exit
    end do
    call expect(f<=p%np,'find compiled callback target')
    call expect(rank1_real_function_callback_target(p,f,4),'match target definition')
    call expect(.not.rank1_real_function_callback_target(p,f,8),'reject wrong required kind')
    r=p%procedures(f)%result_symbol
    d=p%procedures(f)%args(1)
    s=p%expressions(p%symbols(r)%upper_expr)%args(1)
    do case_id=1,4
        bad=p
        select case(case_id)
        case(1)
            bad%symbols(r)%lower_bound=0
        case(2)
            bad%symbols(r)%is_automatic=.false.
        case(3)
            bad%expressions(s)%symbol=r
        case(4)
            bad%symbols(d)%dummy_intent=3
        end select
        call expect(.not.rank1_real_function_callback_target(bad,f,4),'reject forged definition')
    end do
    print '(a)','PASS: rank-one REAL callback shape and eight forged characteristics'
contains
    subroutine expect(ok,label)
        logical,intent(in)::ok
        character(*),intent(in)::label
        if(ok)return
        print '(a)',label
        if(allocated(diag%message))print '(a)',diag%message
        error stop 1
    end subroutine
end program
