program multiple_imported_generic_guards
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    implicit none
    type(program_t) :: p
    type(diagnostic_t) :: d
    character(:), allocatable :: src
    character(4096) :: path
    character(63) :: names(2)
    integer :: n, j, g, m, origins(max_modules), count_origins, ids(2)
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
    m=0;g=0
    do j=1,p%nm
        if(p%modules(j)=='extensions')m=j
    end do
    if(m==0)stop 4
    do j=1,p%ng
        if(p%generics(j)%name=='set_alloc'.and.p%generics(j)%module_id==m)g=j
    end do
    if(g==0)stop 5
    call generic_extension_origins(p,m,'set_alloc',origins,count_origins)
    if(count_origins/=2)stop 6
    if(p%modules(p%generics(origins(1))%module_id)/='numeric_ops'.or. &
       p%modules(p%generics(origins(2))%module_id)/='date_ops')stop 7
    if(.not.valid_merged_generic_origins(p,g,1,origins(:2)))stop 8
    if(valid_merged_generic_origins(p,g,1,origins(2:1:-1)))stop 9
    if(valid_merged_generic_origins(p,g,1,[origins(1),origins(1)]))stop 10
    if(valid_merged_generic_origins(p,g,2,origins(:2)))stop 11
    ids=p%generics(g)%procedures(2:3)
    names=p%generics(g)%procedure_names(2:3)
    p%generics(g)%procedures(2:3)=ids(2:1:-1)
    p%generics(g)%procedure_names(2:3)=names(2:1:-1)
    call verify_frontend(src,p,d)
    if(d%code==0.or.index(d%message,'merged generic source origin')==0)stop 12
    p%generics(g)%procedures(2:3)=ids
    p%generics(g)%procedure_names(2:3)=names
    p%generics(g)%nprocedures=max_named_generic_specifics+1
    d=diagnostic_t()
    call verify_frontend(src,p,d)
    if(d%code==0.or.index(d%message,'invalid generic metadata')==0)stop 13
    p%generics(g)%nprocedures=3
    d=diagnostic_t()
    call verify_frontend(src,p,d)
    if(d%code/=0)stop 14
    print '(a)','ordered multi-parent generic identity, repeats and capacity guarded'
end program
