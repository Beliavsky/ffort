! SPDX-License-Identifier: MIT
program test_series_explicit_out_source_guards
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    implicit none
    character(1), parameter :: nl=achar(10)
    character(*), parameter :: sample= &
        'module mdl'//nl// &
        'implicit none'//nl// &
        'type :: parcel'//nl// &
        'integer :: tag=7'//nl// &
        'real(8), allocatable :: items(:)'//nl// &
        'integer, allocatable :: flags(:)'//nl// &
        'end type'//nl// &
        'contains'//nl// &
        'subroutine fill(x,labels,spare)'//nl// &
        'character(*),intent(in) :: labels(:),spare(:)'//nl// &
        'type(parcel),target,intent(out) :: x(size(labels))'//nl// &
        'type(parcel) :: local'//nl// &
        'x(1)=local'//nl// &
        'x(1)%tag=9'//nl// &
        'end subroutine fill'//nl// &
        'end module mdl'//nl// &
        'program p'//nl// &
        'use mdl,only:parcel,fill'//nl// &
        'implicit none'//nl// &
        'type(parcel),allocatable :: first(:),second(:)'//nl// &
        'character(3) :: a(1),b(1)'//nl// &
        'allocate(first(1),second(1))'//nl// &
        "a=['one']; b=['two']"//nl// &
        'call fill(first,a,b)'//nl// &
        'end program'//nl
    type(program_t) :: p
    type(diagnostic_t) :: d
    integer :: i,j,out,spare,actual,second,bound,stored
    call parse_subset(sample,p,d)
    call expect(d%code==0,'parse')
    call verify_frontend(sample,p,d)
    call expect(d%code==0,'exact explicit-shape declaration, store and actual source')
    out=0;spare=0;actual=0;second=0
    do i=1,p%ns
        if(valid_series_explicit_out_dummy(p,i))out=i
        if(p%symbols(i)%name=='spare')spare=i
        if(p%symbols(i)%name=='second')second=i
    end do
    do i=1,p%nc
        if(p%code(i)%op/=op_call)cycle
        actual=p%code(i)%items(1)
    end do
    call expect(min(out,spare,actual,second)>0,'fixture created candidate IDs')
    j=p%symbols(out)%upper_expr
    bound=p%expressions(j)%args(1)
    stored=p%expressions(bound)%symbol
    p%expressions(bound)%symbol=spare
    call expect(valid_series_explicit_out_dummy(p,out),'otherwise legal alternate SIZE formal metadata')
    d=diagnostic_t()
    call verify_frontend(sample,p,d)
    call expect(d%code/=0,'reject source-inconsistent earlier CHARACTER formal')
    p%expressions(bound)%symbol=stored
    stored=p%expressions(bound)%column
    p%expressions(bound)%column=stored+1
    d=diagnostic_t()
    call verify_frontend(sample,p,d)
    call expect(d%code/=0,'reject a forged SIZE actual occurrence')
    p%expressions(bound)%column=stored
    stored=p%expressions(actual)%symbol
    p%expressions(actual)%symbol=second
    call expect(valid_series_explicit_out_actual(p,actual,out,0),'otherwise legal alternate owning actual metadata')
    d=diagnostic_t()
    call verify_frontend(sample,p,d)
    call expect(d%code/=0,'reject source-inconsistent nominally matching OUT actual')
    p%expressions(actual)%symbol=stored
    print '(a)','PASS: explicit-shape owning OUT source guards'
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
