program elemental_merged_generic_guards
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    implicit none
    type(program_t) :: p
    type(diagnostic_t) :: d
    character(:),allocatable :: source
    character(4096) :: path
    integer :: n,g,i,origins(max_modules),num,l,r,a,b,t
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
    g=0
    do i=1,p%ng
        if(p%generics(i)%name=='num_obs'.and.p%generics(i)%nprocedures==2)g=i
    end do
    if(g==0)stop 4
    call generic_extension_origins(p,p%generics(g)%module_id,'num_obs',origins,num)
    if(num/=1)stop 5
    if(.not.valid_merged_generic_origins(p,g,1,origins(:num)))stop 6
    l=p%generics(g)%procedures(1);r=p%generics(g)%procedures(2)
    a=p%procedures(l)%args(1);b=p%procedures(r)%args(1)
    t=p%symbols(a)%typ
    p%symbols(a)%typ=p%symbols(b)%typ
    if(valid_merged_generic_origins(p,g,1,origins(:num)))stop 7
    p%symbols(a)%typ=t
    p%procedures(l)%is_elemental=.false.
    if(valid_merged_generic_origins(p,g,1,origins(:num)))stop 8
    p%procedures(l)%is_elemental=.true.
    p%procedures(l)%is_pure=.false.
    if(valid_merged_generic_origins(p,g,1,origins(:num)))stop 9
    p%procedures(l)%is_pure=.true.
    p%symbols(a)%is_optional=.true.
    if(valid_merged_generic_origins(p,g,1,origins(:num)))stop 10
    p%symbols(a)%is_optional=.false.
    do i=1,p%ne
        if(p%expressions(i)%generic_id==g.and.p%expressions(i)%kind==ex_user_call.and.p%expressions(i)%rank==1)exit
    end do
    if(i>p%ne)stop 11
    p%expressions(i)%rank=0
    d=diagnostic_t()
    call verify_frontend(source,p,d)
    if(d%code==0)stop 12
    p%expressions(i)%rank=1
    d=diagnostic_t()
    call verify_frontend(source,p,d)
    if(d%code/=0)stop 13
    print '(a)','merged elemental generic provenance, nominal ambiguity, purity and scalar role guards passed'
end program
