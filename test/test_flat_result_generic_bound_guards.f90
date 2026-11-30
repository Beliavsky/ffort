program flat_result_generic_bound_guards
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    implicit none
    type(program_t) :: p
    type(diagnostic_t) :: d
    character(:), allocatable :: src
    character(4096) :: path
    integer :: n,j,root,sym,proc,copy,application,saved
    call get_command_argument(1,path)
    inquire(file=trim(path),size=n)
    if(n<1)stop 1
    allocate(character(n)::src)
    open(10,file=trim(path),status='old',access='stream',form='unformatted')
    read(10)src
    close(10)
    call parse_subset(src,p,d)
    if(d%code/=0)then
        print *,d%message
        stop 2
    end if
    call verify_frontend(src,p,d)
    if(d%code/=0)then
        print *,d%message
        stop 3
    end if
    sym=0;copy=0;application=0
    do j=1,p%ns
        if(p%symbols(j)%name=='answer')sym=j
        if(p%symbols(j)%name=='second')copy=j
    end do
    do j=1,p%ne
        if(valid_compound_flat_result_call(p,j))application=j
    end do
    if(min(sym,copy,application)<1)stop 4
    root=p%symbols(sym)%upper_expr;proc=p%symbols(sym)%scope
    if(.not.valid_explicit_record_result_shape(p,sym,proc))stop 5
    if(.not.valid_compound_integer_generic_call(p,root,require_bound=.true.))stop 6
    p%symbols(copy)%upper_expr=root
    call reject_shape(7)
    p%symbols(copy)%upper_expr=0
    p%symbols(copy)%upper_expr2=root
    call reject_shape(8)
    p%symbols(copy)%upper_expr2=0
    p%procedures(proc)%is_pure=.false.
    call reject_shape(9)
    p%procedures(proc)%is_pure=.true.
    saved=p%symbols(sym)%line
    p%symbols(sym)%line=1
    call reject_shape(10)
    p%symbols(sym)%line=saved
    p%expressions(application)%parenthesized=.true.
    if(valid_compound_flat_result_call(p,application))stop 11
    p%expressions(application)%parenthesized=.false.
    d=diagnostic_t()
    call verify_frontend(src,p,d)
    if(d%code/=0)stop 12
    print '(a)','flat result bound occurrence reuse, purity, declaration order and application wrappers guarded'
contains
    subroutine reject_shape(stat)
        integer,intent(in)::stat
        if(valid_explicit_record_result_shape(p,sym,proc))stop stat
        if(valid_compound_integer_generic_call(p,root,require_bound=.true.))stop stat
        d=diagnostic_t()
        call verify_frontend(src,p,d)
        if(d%code==0)stop stat
    end subroutine
end program
