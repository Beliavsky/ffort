program detached_sequence_guards
    use fi_ir
    use fi_parser, only: parse_subset
    implicit none
    type(program_t)::p
    type(diagnostic_t)::d
    character(:),allocatable::src
    character(4096)::path
    integer::n,root,f,i,pc,previous,old_scope,v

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
    root=0
    do i=1,p%ne
        if(.not.valid_detached_record_vector_result(p,i))cycle
        root=i
        exit
    end do
    if(root<1)stop 3
    f=p%expressions(root)%symbol
    if(p%procedures(f)%is_pure)stop 4
    pc=p%procedures(f)%first
    previous=p%code(pc)%op
    p%code(pc)%op=op_print
    if(valid_detached_record_vector_result(p,root))stop 5
    p%code(pc)%op=previous
    p%code(pc)%target=pc
    if(valid_detached_record_vector_result(p,root))stop 6
    p%procedures(f)%has_impure_prefix=.true.
    if(valid_detached_record_vector_result(p,root))stop 7
    p%procedures(f)%has_impure_prefix=.false.
    old_scope=p%expressions(root)%scope
    p%expressions(root)%scope=0
    if(valid_detached_record_vector_result(p,root))stop 8
    p%expressions(root)%scope=old_scope
    v=p%expressions(p%expressions(root)%args(2))%symbol
    p%symbols(v)%is_target=.true.
    if(valid_detached_record_vector_result(p,root))stop 9
    print '(a)','ordinary detached producer rejects five malformed effect or ownership proofs'
end program
