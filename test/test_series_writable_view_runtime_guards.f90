! SPDX-License-Identifier: MIT
program test_series_writable_view_runtime_guards
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_runtime, only: execute_program
    implicit none
    character(1), parameter :: nl=achar(10)
    character(*), parameter :: sample= &
        'module mdl'//nl// &
        'implicit none'//nl// &
        'type :: parcel'//nl// &
        'integer :: tag=7, stamp=8'//nl// &
        'real(8), allocatable :: items(:)'//nl// &
        'integer, allocatable :: flags(:)'//nl// &
        'end type'//nl// &
        'contains'//nl// &
        'subroutine put_one(item,delta)'//nl// &
        'type(parcel),intent(out) :: item'//nl// &
        'integer,intent(in) :: delta'//nl// &
        'item%tag=delta'//nl// &
        'end subroutine put_one'//nl// &
        'subroutine fill(x,labels)'//nl// &
        'character(*),intent(in) :: labels(:)'//nl// &
        'type(parcel),target,intent(out) :: x(size(labels))'//nl// &
        'type(parcel),pointer :: aa'//nl// &
        'integer :: pick,other'//nl// &
        'pick=1;other=2'//nl// &
        'aa=>x(pick)'//nl// &
        'call put_one(item=aa,delta=21)'//nl// &
        'aa%tag=aa%tag+1'//nl// &
        'end subroutine fill'//nl// &
        'end module mdl'//nl// &
        'program p'//nl// &
        'use mdl,only:parcel,fill'//nl// &
        'implicit none'//nl// &
        'type(parcel),allocatable :: first(:)'//nl// &
        'character(3) :: a(2)'//nl// &
        'allocate(first(2))'//nl// &
        "a=['one','two']"//nl// &
        'call fill(first,a)'//nl// &
        'if(first(1)%tag/=22.or.first(2)%tag/=7)error stop 90'//nl// &
        'end program'//nl
    type(program_t) :: p, bad
    type(diagnostic_t) :: d
    type(value_t) :: raw(2)
    integer :: trial,i,store,assoc,site,actual,view,owner
    trial=0
    call parse_subset(sample,p,d)
    call expect(d%code==0,'parse')
    call execute_program(p,d)
    call expect(d%code==0,'live association, scalar OUT and bound selected-cell store')
    store=0;assoc=0;site=0
    do i=1,p%nc
        if(valid_series_view_field_store(p,p%code(i)))store=i
        if(valid_series_view_association(p,p%code(i)))assoc=i
        if(p%code(i)%op/=op_call)cycle
        if(p%procedures(p%code(i)%symbol)%name/='put_one')cycle
        site=i
    end do
    call expect(min(store,assoc,site)>0,'canonical instruction bindings')
    actual=p%code(site)%items(1)
    view=p%expressions(actual)%symbol
    owner=p%expressions(p%code(assoc)%a)%symbol
    call expect(valid_series_view_out_call(p,p%code(site),1),'canonical direct scalar OUT slot')
    do trial=1,5
        bad=p
        select case(trial)
        case(1)
            bad%expressions(actual)%parenthesized=.true.
        case(2)
            bad%symbols(owner)%is_target=.false.
        case(3)
            bad%code(site)%items(2)=bad%code(store)%a
        case(4)
            bad%code(store)%component=0
        case(5)
            bad%code(assoc)%op=op_assign
        end select
        d=diagnostic_t()
        call execute_program(bad,d)
        call expect(d%code==2,'malformed alias, association, field write or actual must fail closed')
    end do
    trial=6
    raw(1)=value_t(tag=p%symbols(view)%typ)
    raw(2)=value_t(tag=ty_character,s='one')
    d=diagnostic_t()
    call execute_program(p,d,procedure_index=p%symbols(owner)%scope,argument_values=raw)
    call expect(d%code==2,'public raw entry cannot authorize a private explicit OUT view')
    print '(a)','PASS: six writable view runtime guards'
contains
    subroutine expect(ok,what)
        logical,intent(in)::ok
        character(*),intent(in)::what
        if(ok)return
        print '(i0,2a)',trial,': ',what
        if(allocated(d%message))print '(a)',d%message
        error stop 1
    end subroutine
end program
