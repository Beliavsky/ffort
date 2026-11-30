program native_guards
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    implicit none
    type(program_t) :: p
    type(diagnostic_t) :: d
    character(:),allocatable :: source
    character(4096) :: path
    integer :: n,pc,i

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
    if(d%code/=0)then
        print *,d%message
        stop 3
    end if
    pc=p%entry_pc
    if(.not.valid_main_character_data(p,p%code(pc)))stop 4
    i=p%code(pc)%items(1)
    p%expressions(i)%value%s='bad'
    if(.not.valid_main_character_data(p,p%code(pc)))stop 5
    call verify_frontend(source,p,d)
    if(d%code==0)stop 6
    p%code(pc)%scope=1
    if(valid_main_character_data(p,p%code(pc)))stop 7
    print '(a)','MAIN CHARACTER DATA source literals and forged scope guarded'
end program
