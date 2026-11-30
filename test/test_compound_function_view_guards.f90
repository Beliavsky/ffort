program compound_function_view_guards
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    implicit none
    type(program_t) :: p
    type(diagnostic_t) :: d
    character(:), allocatable :: src
    character(4096) :: path
    integer :: n,j,v,f,a,r
    call get_command_argument(1,path)
    inquire(file=trim(path),size=n)
    if(n<1)stop 1
    allocate(character(n)::src)
    open(10,file=trim(path),status='old',access='stream',form='unformatted')
    read(10)src
    close(10)
    call parse_subset(src,p,d)
    if(d%code/=0)stop 2
    call verify_frontend(src,p,d)
    if(d%code/=0)stop 3
    v=0
    do j=1,p%ns
        if(p%symbols(j)%name=='one')v=j
    end do
    if(v<1)stop 4
    f=p%symbols(v)%scope;r=p%procedures(f)%result_symbol;a=p%procedures(f)%args(1)
    if(.not.valid_compound_function_view_local(p,v,f))stop 5
    p%procedures(f)%result_symbol=v
    if(valid_compound_function_view_local(p,v,f))stop 6
    p%procedures(f)%result_symbol=r
    p%symbols(a)%is_target=.false.
    if(valid_compound_function_view_local(p,v,f).or.valid_record_component_uses(p))stop 7
    p%symbols(a)%is_target=.true.
    p%procedures(f)%is_recursive=.true.
    if(valid_compound_function_view_local(p,v,f))stop 8
    p%procedures(f)%is_recursive=.false.
    d=diagnostic_t()
    call verify_frontend(src,p,d)
    if(d%code/=0)stop 9
    print '(a)','compound function view nonescaping result, owner identity and recursion guards passed'
end program
