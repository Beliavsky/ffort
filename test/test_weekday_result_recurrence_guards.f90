program weekday_result_guards
    use fi_ir
    use fi_parser, only: parse_subset
    implicit none
    type(program_t)::p
    type(diagnostic_t)::d
    character(:),allocatable::src
    character(4096)::path
    integer::n,i,pc,r,f,s,m,c,q,ix,old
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
        if(p%code(i)%op/=op_assign)cycle
        if(.not.valid_selected_result_add_call(p,p%code(i)%a,p%code(i)%symbol,p%code(i)%scope))cycle
        pc=i
    end do
    if(pc<1)stop 3
    r=p%code(pc)%a;f=p%code(pc)%scope;s=p%code(pc)%symbol
    m=p%expressions(r)%right;c=p%expressions(m)%args(3);q=p%expressions(c)%left
    if(.not.valid_result_cell_character_query(p,q,s,f))stop 4
    ix=p%expressions(p%expressions(q)%args(1))%left
    old=p%expressions(ix)%right
    p%expressions(ix)%right=p%expressions(ix)%left
    if(valid_selected_result_add_call(p,r,s,f).or.valid_explicit_record_result_element_assignment(p,p%code(pc)))stop 5
    p%expressions(ix)%right=old
    p%procedures(p%expressions(q)%symbol)%has_impure_prefix=.true.
    if(valid_selected_result_add_call(p,r,s,f).or.valid_explicit_record_result_element_assignment(p,p%code(pc)))stop 6
    p%procedures(p%expressions(q)%symbol)%has_impure_prefix=.false.
    p%expressions(c)%op='+'
    if(valid_selected_result_add_call(p,r,s,f).or.valid_explicit_record_result_element_assignment(p,p%code(pc)))stop 7
    p%expressions(c)%op='=='
    p%expressions(p%expressions(r)%left)%parenthesized=.true.
    if(valid_selected_result_add_call(p,r,s,f).or.valid_explicit_record_result_element_assignment(p,p%code(pc)))stop 8
    print '(a)','four malformed selected record weekday ADD proofs rejected'
end program
