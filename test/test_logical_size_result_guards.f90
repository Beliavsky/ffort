program logical_size_result_guards
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    implicit none
    type(program_t) :: p
    type(diagnostic_t) :: d
    character(:),allocatable :: source
    character(4096) :: path
    integer :: n,j,f,tf,dates,root,arg,local,actual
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
    f=0;local=0
    do j=1,p%np
        if(p%procedures(j)%name=='flags')f=j
        if(p%procedures(j)%name=='size_other')local=j
    end do
    if(f<1.or.local<1)stop 4
    tf=p%procedures(f)%result_symbol;dates=p%procedures(f)%args(1)
    root=p%symbols(tf)%upper_expr
    if(root<1.or.p%symbols(tf)%typ/=ty_logical.or.p%symbols(tf)%rank/=1)stop 5
    if(.not.valid_automatic_bound(p,root,f))stop 6
    associate(e=>p%expressions(root))
    if(e%kind/=ex_call.or.e%op/='size'.or.e%generic_id/=0.or.e%symbol/=0)stop 7
    if(.not.allocated(e%args))stop 8
    if(size(e%args)/=1)stop 9
    arg=e%args(1)
    end associate
    if(p%expressions(arg)%symbol/=dates)stop 10
    actual=0
    do j=1,p%ne
        if(p%expressions(j)%kind==ex_user_call.and.p%expressions(j)%symbol==local)actual=j
    end do
    if(actual==0)stop 11
    p%expressions(root)%args(1)=p%expressions(actual)%args(1)
    if(valid_automatic_bound(p,root,f))stop 12
    print '(a)','logical result SIZE chose intrinsic for dates and preserved the distinct exact named call'
end program
