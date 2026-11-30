program imported_compound_bound_guards
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    implicit none
    type(program_t) :: p
    type(diagnostic_t) :: d
    character(:), allocatable :: src
    character(4096) :: path
    integer :: n,s,r,a,g,scope,m,u,j,bad,axis_two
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
    s=0
    do j=1,p%ns
        if(p%symbols(j)%name=='scratch')s=j
    end do
    if(s==0)stop 4
    r=p%symbols(s)%upper_expr
    if(r<1.or.r>p%ne)stop 5
    if(.not.valid_compound_integer_generic_call(p,r))stop 6
    if(.not.valid_automatic_bound(p,r,p%symbols(s)%scope))stop 7
    scope=p%expressions(r)%scope
    g=p%expressions(r)%generic_id
    if(.not.imported_compound_bound_generic(p,g,scope))stop 8
    m=p%generics(g)%module_id;u=0
    do j=1,p%nu
        if(p%uses(j)==m.and.p%use_scopes(j)==-p%procedures(scope)%module_id)u=j
    end do
    if(u==0)stop 9
    p%use_only(u)=.false.
    if(valid_compound_integer_generic_call(p,r))stop 10
    p%use_only(u)=.true.
    a=p%expressions(p%expressions(r)%args(1))%symbol
    if(a<1.or.a>p%ns)stop 11
    p%symbols(a)%dummy_intent=3
    if(valid_compound_integer_generic_call(p,r))stop 12
    p%symbols(a)%dummy_intent=1
    p%symbols(s)%upper_expr=0
    if(valid_compound_integer_generic_call(p,r))stop 13
    p%symbols(s)%upper_expr=r
    bad=p%expressions(r)%symbol
    do j=1,p%generics(g)%nprocedures
        if(p%generics(g)%procedures(j)/=bad)then
            p%expressions(r)%symbol=p%generics(g)%procedures(j)
            exit
        end if
    end do
    if(j>p%generics(g)%nprocedures.or.valid_compound_integer_generic_call(p,r))stop 14
    p%expressions(r)%symbol=bad
    if(.not.valid_compound_integer_generic_call(p,r))stop 15
    axis_two=p%symbols(s)%upper_expr2
    if(axis_two==r.or..not.valid_compound_integer_generic_call(p,axis_two))stop 16
    p%symbols(s)%upper_expr2=r
    if(valid_compound_integer_generic_call(p,r))stop 17
    p%symbols(s)%upper_expr2=axis_two
    p%symbols(s)%lower_bound2=2
    if(valid_compound_integer_generic_call(p,r).or.valid_compound_integer_generic_call(p,axis_two))stop 18
    p%symbols(s)%lower_bound2=1
    p%symbols(s)%upper_expr=axis_two
    p%symbols(s)%upper_expr2=r
    d=diagnostic_t()
    call verify_frontend(src,p,d)
    if(d%code==0)stop 19
    print '(a)','independent bound source order, import, readonly owner and chosen specific guarded' 
end program
