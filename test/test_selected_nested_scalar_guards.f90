program native_guards
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    implicit none
    type(program_t) :: p
    type(diagnostic_t) :: d
    character(:),allocatable :: source
    character(4096) :: path
    integer :: i,n,x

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
    call verify_frontend(source,p,d)
    if(d%code/=0)then
        print *,d%message
        stop 3
    end if
    x=0
    do i=1,p%ne
        if(.not.valid_selected_nested_scalar_value(p,i))cycle
        if(p%expressions(i)%symbol==1) x=i
    end do
    if(x<1)stop 4
    p%expressions(x)%symbol=2 ! wrong nominal clock type
    if(valid_record_component_uses(p))stop 5
    p%expressions(x)%symbol=3 ! same nominal DATE type, wrong source field
    if(.not.valid_record_component_uses(p))stop 6
    call verify_frontend(source,p,d)
    if(d%code==0)stop 7
    print '(a)','selected scalar nominal and physical field identity guarded'
end program
