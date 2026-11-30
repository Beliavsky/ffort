program compound_target_function_guards
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    implicit none
    type(program_t) :: p
    type(diagnostic_t) :: d
    character(:), allocatable :: src
    character(4096) :: path
    integer :: n,j,c,a,s,f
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
    c=0
    do j=1,p%ne
        if(p%expressions(j)%kind/=ex_user_call)cycle
        f=p%expressions(j)%symbol
        if(p%procedures(f)%name=='score')c=j
    end do
    if(c<1)stop 4
    f=p%expressions(c)%symbol; a=p%expressions(c)%args(1); s=p%procedures(f)%args(1)
    if(.not.valid_compound_owning_target_dummy(p,s))stop 5
    if(.not.valid_record_component_uses(p))stop 6
    p%symbols(s)%is_target=.false.
    if(valid_record_component_uses(p))stop 7
    p%symbols(s)%is_target=.true.
    p%expressions(a)%parenthesized=.true.
    if(valid_record_component_uses(p))stop 8
    p%expressions(a)%parenthesized=.false.
    p%expressions(c)%generic_id=1
    if(valid_record_component_uses(p))stop 9
    p%expressions(c)%generic_id=0
    p%procedures(f)%is_recursive=.true.
    if(valid_record_component_uses(p))stop 10
    p%procedures(f)%is_recursive=.false.
    d=diagnostic_t()
    call verify_frontend(src,p,d)
    if(d%code/=0)stop 11
    print '(a)','compound function TARGET exact use and rank-one readonly guards passed'
end program
