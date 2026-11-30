! SPDX-License-Identifier: MIT
program test_series_writable_view_source_guards
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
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
        'subroutine put_one(item)'//nl// &
        'type(parcel),intent(out) :: item'//nl// &
        'item%tag=21'//nl// &
        'end subroutine put_one'//nl// &
        'subroutine fill(x,labels)'//nl// &
        'character(*),intent(in) :: labels(:)'//nl// &
        'type(parcel),target,intent(out) :: x(size(labels))'//nl// &
        'type(parcel),pointer :: aa'//nl// &
        'integer :: pick,other'//nl// &
        'pick=1;other=2'//nl// &
        'aa=>x(pick)'//nl// &
        'call put_one(item=aa)'//nl// &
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
        'print "(2(i0,1x))",first(1)%tag,first(2)%tag'//nl// &
        'end program'//nl
    type(program_t) :: p
    type(diagnostic_t) :: d
    integer :: i,store,assoc,actual,selector,other,bak
    call parse_subset(sample,p,d)
    call expect(d%code==0,'parse')
    call verify_frontend(sample,p,d)
    call expect(d%code==0,'exact writable view association, call and field store source')
    store=0;assoc=0;actual=0;other=0
    do i=1,p%ns
        if(p%symbols(i)%name=='other')other=i
    end do
    do i=1,p%nc
        if(valid_series_view_field_store(p,p%code(i)))store=i
        if(p%code(i)%op==op_pointer_assign)then
            if(valid_series_view_association(p,p%code(i)))assoc=i
        end if
        if(p%code(i)%op/=op_call)cycle
        if(p%procedures(p%code(i)%symbol)%name/='put_one')cycle
        actual=p%code(i)%items(1)
    end do
    call expect(min(store,assoc,actual,other)>0,'fixture created view operation IDs')
    bak=p%code(store)%component
    p%code(store)%component=2
    call expect(valid_series_view_field_store(p,p%code(store)),'otherwise legal equally typed alternate component')
    d=diagnostic_t()
    call verify_frontend(sample,p,d)
    call expect(d%code/=0,'reject source-inconsistent writable component')
    p%code(store)%component=bak
    bak=p%code(store)%column
    p%code(store)%column=bak+1
    call expect(valid_series_view_field_store(p,p%code(store)),'otherwise legal store with shifted occurrence')
    d=diagnostic_t()
    call verify_frontend(sample,p,d)
    call expect(d%code/=0,'reject forged store target occurrence')
    p%code(store)%column=bak
    selector=p%expressions(p%code(assoc)%a)%left
    bak=p%expressions(selector)%symbol
    p%expressions(selector)%symbol=other
    call expect(valid_series_view_association(p,p%code(assoc)),'otherwise legal alternate scalar selector')
    d=diagnostic_t()
    call verify_frontend(sample,p,d)
    call expect(d%code/=0,'reject source-inconsistent association selector')
    p%expressions(selector)%symbol=bak
    bak=p%expressions(actual)%column
    p%expressions(actual)%column=bak+1
    d=diagnostic_t()
    call verify_frontend(sample,p,d)
    call expect(d%code/=0,'reject forged writable keyword actual occurrence')
    p%expressions(actual)%column=bak
    print '(a)','PASS: writable local record view source guards'
contains
    subroutine expect(ok,what)
        logical,intent(in)::ok
        character(*),intent(in)::what
        if(ok)return
        print '(a)',what
        if(allocated(d%message))print '(a)',d%message
        error stop 1
    end subroutine
end program
