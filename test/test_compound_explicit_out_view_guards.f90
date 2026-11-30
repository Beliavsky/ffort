program compound_explicit_out_view_guards
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    implicit none
    type(program_t) :: p
    type(diagnostic_t) :: d
    character(:),allocatable :: source
    character(4096) :: path
    integer :: n,i,proc,x,alias_owner,pc,root,seed,store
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
    proc=0
    do i=1,p%np
        if(p%procedures(i)%name=='populate')proc=i
    end do
    if(proc==0)stop 4
    seed=0;pc=0;store=0
    do i=1,p%ns
        if(p%symbols(i)%scope==proc.and.p%symbols(i)%name=='seed')seed=i
    end do
    do i=p%procedures(proc)%first,p%procedures(proc)%last
        if(p%code(i)%op==op_pointer_assign)pc=i
    end do
    if(pc==0.or.seed==0)stop 5
    x=p%code(pc)%symbol;root=p%code(pc)%a;alias_owner=p%expressions(root)%symbol
    if(.not.valid_compound_series_out(p,alias_owner))stop 6
    if(.not.valid_series_writable_view_local(p,x,proc).or..not.compound_series_out_view_edge(p,root))stop 7
    do i=p%procedures(proc)%first,p%procedures(proc)%last
        if(p%code(i)%op==op_assign.and.p%code(i)%symbol==x)store=i
    end do
    if(store==0)stop 8
    if(.not.valid_series_view_field_store(p,p%code(store)))stop 9
    p%expressions(root)%symbol=seed
    if(valid_series_view_association(p,p%code(pc)).or.compound_series_out_view_edge(p,root))stop 10
    p%expressions(root)%symbol=alias_owner
    p%expressions(root)%parenthesized=.true.
    if(compound_series_out_view_edge(p,root).or.valid_record_component_uses(p))stop 11
    p%expressions(root)%parenthesized=.false.
    p%code(store)%component=0
    if(valid_series_view_field_store(p,p%code(store)).or.valid_record_component_uses(p))stop 12
    print '(a)','explicit compound output view requires exact owner, bare selector and primitive field'
end program
