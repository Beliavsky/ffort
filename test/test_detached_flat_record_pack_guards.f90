program record_pack_guards
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_runtime, only: execute_program
    implicit none
    type(program_t)::p
    type(diagnostic_t)::d
    character(:),allocatable::src
    character(4096)::path
    integer::count,i,r,m,f,a,s,pc

    call get_command_argument(1,path)
    inquire(file=trim(path),size=count)
    if(count<1)stop 1
    allocate(character(count)::src)
    open(10,file=trim(path),status='old',access='stream',form='unformatted')
    read(10) src
    close(10)
    call parse_subset(src,p,d)
    if(d%code/=0)then
        print *,d%message
        stop 2
    end if
    r=0
    do i=1,p%ne
        if(.not.valid_record_pack_descriptor(p,p%expressions(i),i))cycle
        if(p%expressions(p%expressions(i)%args(2))%kind==ex_user_call)r=i
    end do
    if(r<1)stop 3
    a=p%expressions(r)%args(1);m=p%expressions(r)%args(2);s=p%expressions(a)%symbol
    f=p%expressions(m)%symbol
    p%procedures(f)%has_impure_prefix=.true.
    if(valid_pack_header(p,r).or.valid_record_component_uses(p))stop 4
    p%procedures(f)%has_impure_prefix=.false.
    p%expressions(p%expressions(m)%args(1))%symbol=0
    if(valid_pack_header(p,r).or.valid_record_component_uses(p))stop 5
    p%expressions(p%expressions(m)%args(1))%symbol=s
    p%expressions(a)%parenthesized=.true.
    if(valid_pack_header(p,r).or.valid_record_component_uses(p))stop 6
    p%expressions(a)%parenthesized=.false.
    p%symbols(s)%is_target=.true.
    if(valid_pack_header(p,r).or.valid_record_component_uses(p))stop 7
    p%symbols(s)%is_target=.false.
    pc=0
    do i=1,p%nc
        if(p%code(i)%op/=op_call.or..not.allocated(p%code(i)%items))cycle
        if(any(p%code(i)%items==r))pc=i
    end do
    if(pc<1)stop 8
    p%code(pc)%op=op_print
    if(valid_record_component_uses(p))stop 9
    call execute_program(p,d)
    if(d%code/=2)stop 10
    print '(a)','five malformed flat record PACK associations rejected'
end program
