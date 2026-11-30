program native_guards
    use fi_ir
    use fi_parser, only: parse_subset
    implicit none
    type(program_t) :: p
    type(diagnostic_t) :: d
    character(:), allocatable :: source
    character(4096) :: path
    integer :: i,n,root,f,k,m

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
    root=0;m=0
    do i=1,p%ne
        if(.not.valid_selected_owner_inquiry_descriptor(p,i))cycle
        root=i;m=m+1
    end do
    if(m/=2)stop 3
    f=p%expressions(root)%scope;k=p%procedures(f)%first
    p%code(k)%target=p%code(k)%target+1
    if(valid_selected_owner_inquiry_descriptor(p,root))stop 4
    p%code(k)%target=p%code(k)%target-1
    if(.not.valid_selected_owner_inquiry_descriptor(p,root))stop 5
    p%expressions(root)%symbol=2
    if(valid_selected_owner_inquiry_descriptor(p,root))stop 6
    print '(a)','owned inquiry descriptor proof requires exact branch and component'
end program
