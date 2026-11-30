program module_numeric_save_guards
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    implicit none
    type(program_t) :: p
    type(diagnostic_t) :: d
    character(:),allocatable :: source
    character(4096) :: path
    integer :: n,i,v,r,which
    call get_command_argument(1,path)
    inquire(file=trim(path),size=n)
    if(n<1)stop 1
    allocate(character(n)::source)
    open(10,file=trim(path),status='old',access='stream',form='unformatted')
    read(10)source
    close(10)
    do which=1,6
        call parse_subset(source,p,d)
        if(d%code/=0)stop 2
        v=0;r=0
        do i=1,p%ns
            if(p%symbols(i)%name=='vorder')v=i
            if(p%symbols(i)%name=='vsmall')r=i
        end do
        if(v==0.or.r==0)stop 3
        if(.not.valid_module_allocatable_numeric_save(p,v))stop 4
        if(.not.valid_uninitialized_module_numeric_save(p,r))stop 5
        if(p%symbols(v)%is_saved.or.p%symbols(r)%is_saved)stop 6
        select case(which)
        case(2);p%symbols(v)%rank=2
        case(3);p%symbols(v)%is_target=.true.
        case(4);p%symbols(r)%is_saved=.true.
        case(5);p%symbols(r)%parameter_ready=.true.
        case(6);p%symbols(r)%real_kind=16
        end select
        if(which==2.or.which==3)then
            if(valid_module_allocatable_numeric_save(p,v))stop 7
        else if(which>=4)then
            if(valid_uninitialized_module_numeric_save(p,r))stop 8
        end if
        call verify_frontend(source,p,d)
        if((d%code==0).neqv.(which==1))stop 9
    end do
    print '(a)','module numeric SAVE: 6 native checks passed'
end program
