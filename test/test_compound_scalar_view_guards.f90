program compound_scalar_view_guards
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    implicit none
    type(program_t) :: p
    type(diagnostic_t) :: d
    character(:), allocatable :: src
    character(4096) :: path
    integer :: n,j,assoc,view,owner,root,call_expr,proc,dummy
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
    assoc=0;call_expr=0
    do j=1,p%nc
        if(valid_series_view_association(p,p%code(j)))assoc=j
    end do
    if(assoc<1)stop 4
    view=p%code(assoc)%symbol;root=p%code(assoc)%a;owner=p%expressions(root)%symbol
    do j=1,p%ne
        if(p%expressions(j)%kind/=ex_user_call.or..not.allocated(p%expressions(j)%args))cycle
        if(size(p%expressions(j)%args)/=1)cycle
        if(.not.valid_series_view_ref(p,p%expressions(j)%args(1)))cycle
        call_expr=j
    end do
    if(call_expr<1)stop 5
    proc=p%expressions(call_expr)%symbol;dummy=p%procedures(proc)%args(1)
    j=p%expressions(call_expr)%args(1)
    if(.not.valid_series_view_actual(p,j,dummy,p%expressions(j)%scope))stop 6
    if(valid_series_writable_view_local(p,view,p%code(assoc)%scope))stop 7
    p%symbols(owner)%is_target=.false.
    if(valid_series_view_association(p,p%code(assoc)).or.valid_record_component_uses(p))stop 8
    p%symbols(owner)%is_target=.true.
    p%expressions(root)%parenthesized=.true.
    if(valid_series_view_association(p,p%code(assoc)).or.valid_record_component_uses(p))stop 9
    p%expressions(root)%parenthesized=.false.
    p%symbols(dummy)%dummy_intent=3
    if(valid_series_view_actual(p,j,dummy,p%expressions(j)%scope).or.valid_record_component_uses(p))stop 10
    p%symbols(dummy)%dummy_intent=1
    p%procedures(proc)%is_pure=.false.
    if(valid_series_view_actual(p,j,dummy,p%expressions(j)%scope).or.valid_record_component_uses(p))stop 11
    p%procedures(proc)%is_pure=.true.
    d=diagnostic_t()
    call verify_frontend(src,p,d)
    if(d%code/=0)stop 12
    print '(a)','compound scalar view association, exact owner, readonly mode and PURE consumer guards passed'
end program
