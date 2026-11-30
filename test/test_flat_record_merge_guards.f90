program native_guards
    use fi_ir
    use fi_parser, only: parse_subset
    implicit none
    type(program_t) :: p
    type(diagnostic_t) :: d
    character(:), allocatable :: source
    character(4096) :: path
    integer :: i,n,root,k

    call get_command_argument(1,path)
    inquire(file=trim(path),size=n)
    if(n<1)stop 1
    allocate(character(n)::source)
    open(10,file=trim(path),status='old',access='stream',form='unformatted')
    read(10)source
    close(10)
    call parse_subset(source,p,d)
    if(d%code/=0)then
        print *,d%message
        stop 2
    end if
    root=0
    do i=1,p%ne
        if(.not.valid_flat_scalar_record_merge(p,p%expressions(i),i))cycle
        root=i
        exit
    end do
    if(root<1)stop 3
    associate(e=>p%expressions(root))
    k=e%args(3)
    e%args(3)=root
    if(valid_flat_scalar_record_merge(p,e,root))stop 4
    e%args(3)=k
    if(.not.valid_flat_scalar_record_merge(p,e,root))stop 5
    k=p%expressions(e%args(1))%symbol
    p%symbols(k)%is_optional=.true.
    if(valid_flat_scalar_record_merge(p,e,root))stop 6
    end associate
    print '(a)','derived MERGE rejects cyclic mask and forged optional source'
end program
