program record_intrinsic_extension_guards
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    implicit none
    type(program_t) :: p
    type(diagnostic_t) :: d
    type(expr_t) :: original
    character(:), allocatable :: src
    character(4096) :: path
    integer :: n, j, g, user, native, dummy, old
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
    g=0;user=0;native=0
    do j=1,p%ng
        if(p%generics(j)%name=='allocated')g=j
    end do
    if(g==0)stop 4
    do j=1,p%ne
        if(p%expressions(j)%scope/=0)cycle
        if(p%expressions(j)%kind==ex_user_call.and.p%expressions(j)%generic_id==g)user=j
        if(p%expressions(j)%kind==ex_call.and.p%expressions(j)%op=='allocated')native=j
    end do
    if(min(user,native)==0)stop 5
    original=p%expressions(user)
    p%expressions(user)%kind=ex_call
    p%expressions(user)%op='allocated'
    p%expressions(user)%symbol=0
    p%expressions(user)%generic_id=0
    call verify_frontend(src,p,d)
    if(d%code==0.or.index(d%message,'ALLOCATED requires allocatable array')==0)then
        print *,d%message
        stop 6
    end if
    p%expressions(user)=original
    original=p%expressions(native)
    p%expressions(native)%kind=ex_user_call
    p%expressions(native)%op=''
    p%expressions(native)%symbol=p%generics(g)%procedures(1)
    p%expressions(native)%generic_id=g
    d=diagnostic_t()
    call verify_frontend(src,p,d)
    if(d%code==0)stop 7
    p%expressions(native)=original
    dummy=p%procedures(p%generics(g)%procedures(1))%args(1)
    old=p%symbols(dummy)%typ
    p%symbols(dummy)%typ=ty_integer
    d=diagnostic_t()
    call verify_frontend(src,p,d)
    if(d%code==0.or.(index(d%message,'invalid record intrinsic extension signature')==0.and. &
       index(d%message,'component base schema differs')==0))then
        print *,d%message
        stop 8
    end if
    p%symbols(dummy)%typ=old
    d=diagnostic_t()
    call verify_frontend(src,p,d)
    if(d%code/=0)stop 9
    print '(a)','native intrinsic and nominal record generic roles remain independently guarded'
end program
