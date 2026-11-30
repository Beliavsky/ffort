program character_size_bound_guards
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    implicit none
    type(program_t) :: p
    type(diagnostic_t) :: d
    character(:), allocatable :: src
    character(4096) :: path
    integer :: n,j,s,b,a,sc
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
    s=0
    do j=1,p%ns
        if(p%symbols(j)%name=='ipos')s=j
    end do
    if(s<1)stop 4
    b=p%symbols(s)%upper_expr;sc=p%symbols(s)%scope
    if(.not.valid_automatic_bound(p,b,sc))stop 5
    if(p%expressions(b)%kind/=ex_call.or.p%expressions(b)%op/='size'.or.p%expressions(b)%generic_id/=0)stop 6
    a=p%expressions(b)%args(1)
    p%expressions(a)%scope=0
    call verify_frontend(src,p,d)
    if(d%code==0)stop 7
    p%expressions(a)%scope=sc
    d=diagnostic_t()
    p%expressions(b)%op='sum'
    call verify_frontend(src,p,d)
    if(d%code==0)stop 8
    p%expressions(b)%op='size'
    d=diagnostic_t()
    call verify_frontend(src,p,d)
    if(d%code/=0)stop 9
    print '(a)','CHARACTER SIZE fallback source occurrence and bound metadata guards passed'
end program
