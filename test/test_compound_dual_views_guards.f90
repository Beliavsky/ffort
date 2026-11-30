program compound_dual_view_guards
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    implicit none
    type(program_t) :: p
    type(diagnostic_t) :: d
    character(:),allocatable :: source
    character(4096) :: path
    integer :: n,j,a,b,owner,f,x,y,k,dest,saved_first,saved_last,tail
    call get_command_argument(1,path)
    inquire(file=trim(path),size=n)
    if(n<1)stop 1
    allocate(character(n)::source)
    open(10,file=trim(path),status='old',access='stream',form='unformatted')
    read(10)source
    close(10)
    call parse_subset(source,p,d)
    if(d%code/=0)stop 2
    call verify_frontend(source,p,d)
    if(d%code/=0)stop 3
    a=0;b=0;x=0;y=0;k=0
    do j=1,p%ns
        if(p%symbols(j)%name=='aa')a=j
        if(p%symbols(j)%name=='dff')b=j
    end do
    if(a<1.or.b<1)stop 4
    f=p%symbols(a)%scope
    owner=p%procedures(f)%result_symbol
    do j=p%procedures(f)%first,p%procedures(f)%last
        associate(i=>p%code(j))
        if(i%op==op_pointer_assign.and.i%symbol==a)x=j
        if(i%op==op_pointer_assign.and.i%symbol==b)y=j
        if(i%op==op_assign.and.i%symbol==b)k=j
        end associate
    end do
    if(min(x,y,k)<1)stop 5
    if(.not.valid_compound_function_view_local(p,a,f).or..not.valid_compound_function_view_local(p,b,f))stop 6
    if(valid_series_writable_view_local(p,a,f).or..not.valid_series_writable_view_local(p,b,f))stop 7
    if(.not.valid_series_view_field_store(p,p%code(k)))stop 8
    dest=p%code(y)%a
    p%code(y)%a=p%code(x)%a
    if(valid_compound_function_view_local(p,b,f).or.valid_record_component_uses(p))stop 9
    p%code(y)%a=dest
    p%code(k)%symbol=a
    if(valid_series_view_field_store(p,p%code(k)).or.valid_record_component_uses(p))stop 10
    p%code(k)%symbol=b
    p%symbols(owner)%is_target=.false.
    if(valid_series_view_association(p,p%code(y)).or.valid_record_component_uses(p))stop 11
    p%symbols(owner)%is_target=.true.
    p%code(y)%line=p%code(y)%line+1
    d=diagnostic_t()
    call verify_frontend(source,p,d)
    if(d%code==0)stop 12
    p%code(y)%line=p%code(y)%line-1
    d=diagnostic_t()
    call verify_frontend(source,p,d)
    if(d%code/=0)stop 13
    ! A separately evaluated constant may see a declaration-only prefix.
    ! The same incomplete source must not qualify as executable metadata.
    do j=1,p%ne
        if(p%expressions(j)%kind/=ex_variable)cycle
        if(p%expressions(j)%symbol==p%procedures(f)%args(1))exit
    end do
    if(j>p%ne)stop 16
    p%nc=0;p%ne=j
    p%procedures(f)%first=0;p%procedures(f)%last=0
    if(valid_record_component_uses(p))stop 14
    if(.not.valid_record_component_uses_during_constant(p))stop 15
    print '(a)','dual compound views validate distinct owner roles, writes, source and freshness metadata'
end program
