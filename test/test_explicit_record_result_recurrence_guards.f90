program guarded_explicit_result_recurrence
    use fi_ir
    use fi_parser, only: parse_subset
    implicit none
    type(program_t)::p
    type(diagnostic_t)::d
    character(:),allocatable::src
    character(4096)::path
    integer::n,pc,i,f,s,root,arg,save

    call get_command_argument(1,path)
    inquire(file=trim(path),size=n)
    if(n<1) stop 1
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
        if(valid_explicit_result_recurrence_call(p,p%code(i)%a,p%code(i)%symbol,p%code(i)%scope))pc=i
    end do
    if(pc<1)stop 3
    s=p%code(pc)%symbol;f=p%code(pc)%scope;root=p%code(pc)%a
    arg=p%expressions(root)%args(1)
    save=p%expressions(root)%generic_id
    p%expressions(root)%generic_id=0
    if(valid_explicit_result_recurrence_call(p,root,s,f))stop 4
    p%expressions(root)%generic_id=save
    p%expressions(arg)%parenthesized=.true.
    if(valid_explicit_result_recurrence_call(p,root,s,f))stop 5
    p%expressions(arg)%parenthesized=.false.
    p%expressions(arg)%symbol=0
    if(valid_explicit_result_recurrence_call(p,root,s,f))stop 6
    p%expressions(arg)%symbol=s
    p%expressions(arg)%rank=1
    if(valid_explicit_result_recurrence_call(p,root,s,f))stop 7
    p%expressions(arg)%rank=0
    p%procedures(p%expressions(root)%symbol)%has_impure_prefix=.true.
    if(valid_explicit_result_recurrence_call(p,root,s,f))stop 8
    print '(a)','five malformed RESULT recurrences rejected'
end program
