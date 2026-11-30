program record_implied_do_guards
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_runtime, only: execute_program
    implicit none
    type(program_t)::p
    type(diagnostic_t)::d
    character(:),allocatable::src
    character(4096)::path
    integer::n,i,pc,tail,r,s,t,sc,k

    call get_command_argument(1,path)
    inquire(file=trim(path),size=n)
    if(n<1)stop 1
    allocate(character(n)::src)
    open(10,file=trim(path),status='old',access='stream',form='unformatted')
    read(10) src
    close(10)
    call parse_subset(src,p,d)
    if(d%code/=0)then
        print *,d%message
        stop 2
    end if
    pc=0
    do i=1,p%nc
        if(valid_internal_input_do(p,p%code(i)))pc=i
    end do
    if(pc<1)stop 3
    tail=p%code(pc)%items(2);r=p%code(pc)%items(1)
    s=p%expressions(tail)%symbol;t=p%expressions(tail)%typ-ty_derived_base
    sc=p%expressions(tail)%scope
    p%expressions(tail)%scope=0
    if(valid_internal_read(p,p%code(pc)))stop 4
    p%expressions(tail)%scope=sc
    p%symbols(s)%dummy_intent=1
    if(valid_internal_read(p,p%code(pc)))stop 5
    p%symbols(s)%dummy_intent=2
    p%derived_types(t)%component_ranks(1)=1
    if(valid_internal_read(p,p%code(pc)))stop 6
    p%derived_types(t)%component_ranks(1)=0
    p%expressions(tail)%parenthesized=.true.
    if(valid_internal_read(p,p%code(pc)))stop 7
    p%expressions(tail)%parenthesized=.false.
    k=p%code(pc)%b
    p%code(pc)%b=p%expressions(r)%right
    if(valid_internal_read(p,p%code(pc)))stop 8
    p%code(pc)%b=k
    p%code(pc)%items=[tail,r]
    if(valid_internal_read(p,p%code(pc)))stop 9
    p%code(pc)%items=[r,tail]
    p%symbols(s)%is_target=.true.
    if(valid_internal_read(p,p%code(pc)))stop 10
    call execute_program(p,d)
    if(d%code/=2)stop 11
    print '(a)','seven malformed scalar record READ transfers rejected'
end program
