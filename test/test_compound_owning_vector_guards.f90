program compound_owning_vector_guards
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    implicit none
    type(program_t) :: p
    type(diagnostic_t) :: d
    character(:), allocatable :: src
    character(4096) :: path
    integer :: n, j, k, f, s, selected, copy, whole, rhs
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
    selected=0;copy=0;f=0;whole=0
    do j=1,p%np
        if(p%procedures(j)%name=='inspect_one')f=j
    end do
    do j=1,p%ne
        if(valid_compound_owning_vector_element(p,j))selected=j
    end do
    do j=1,p%nc
        if(valid_compound_owning_element_assignment(p,p%code(j)))copy=j
        if(p%code(j)%op/=op_call.or..not.allocated(p%code(j)%items))cycle
        k=p%code(j)%symbol
        if(k<1.or.k>p%np)cycle
        if(p%procedures(k)%name/='relay')cycle
        s=p%procedures(k)%args(1)
        if(valid_compound_owning_vector_actual(p,p%code(j)%items(1),s,p%code(j)%scope))whole=j
    end do
    if(min(selected,whole,copy,f)<1)stop 4
    s=p%procedures(f)%args(1)
    if(.not.valid_compound_owning_scalar_actual(p,selected,s,p%expressions(selected)%scope))stop 5
    p%expressions(selected)%parenthesized=.true.
    if(valid_compound_owning_vector_element(p,selected).or.valid_record_component_uses(p))stop 6
    p%expressions(selected)%parenthesized=.false.
    p%symbols(s)%dummy_intent=3
    if(valid_compound_owning_scalar_actual(p,selected,s,p%expressions(selected)%scope).or.valid_record_component_uses(p))stop 7
    p%symbols(s)%dummy_intent=1
    k=p%code(whole)%items(1)
    f=p%code(whole)%symbol
    s=p%procedures(f)%args(1)
    p%symbols(s)%is_optional=.true.
    if(valid_compound_owning_vector_actual(p,k,s,p%code(whole)%scope).or.valid_record_component_uses(p))stop 8
    p%symbols(s)%is_optional=.false.
    rhs=p%code(copy)%a
    p%expressions(rhs)%parenthesized=.true.
    if(valid_compound_owning_element_assignment(p,p%code(copy)))stop 9
    d=diagnostic_t()
    call verify_frontend(src,p,d)
    if(d%code==0)stop 10
    p%expressions(rhs)%parenthesized=.false.
    d=diagnostic_t()
    call verify_frontend(src,p,d)
    if(d%code/=0)stop 11
    print '(a)','compound owner actual, mode and vector shape mutations guarded'
end program
