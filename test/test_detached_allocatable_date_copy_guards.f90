program date_copy_guards
    use fi_ir
    use fi_parser, only: parse_subset
    implicit none
    type(program_t)::p
    type(diagnostic_t)::diag
    character(:),allocatable::src
    character(4096)::path
    integer::n,i,root,f,alloc_pc,call_pc,callee,z,old
    call get_command_argument(1,path)
    inquire(file=trim(path),size=n)
    if(n<1)stop 1
    allocate(character(n)::src)
    open(10,file=trim(path),status='old',access='stream',form='unformatted')
    read(10)src
    close(10)
    call parse_subset(src,p,diag)
    if(diag%code/=0)then
        print *,diag%message
        stop 2
    end if
    root=0;f=0
    do i=1,p%ne
        if(.not.valid_detached_record_vector_result(p,i))cycle
        if(p%procedures(p%expressions(i)%symbol)%name=='between')root=i
    end do
    if(root<1)stop 3
    f=p%expressions(root)%symbol
    alloc_pc=0;call_pc=0
    do i=p%procedures(f)%first,p%procedures(f)%last
        if(p%code(i)%op==op_allocate)alloc_pc=i
        if(p%code(i)%op==op_call)call_pc=i
    end do
    if(alloc_pc<1.or.call_pc<1)stop 4
    z=p%code(alloc_pc)%items(2)
    p%expressions(z)%value%i=1
    if(valid_detached_record_vector_result(p,root))stop 5
    p%expressions(z)%value%i=0
    callee=p%code(call_pc)%symbol
    p%procedures(callee)%is_pure=.false.
    if(valid_detached_record_vector_result(p,root))stop 6
    p%procedures(callee)%is_pure=.true.
    old=p%code(call_pc)%items(2)
    p%code(call_pc)%items(2)=p%code(call_pc)%items(1)
    if(valid_detached_record_vector_result(p,root))stop 7
    p%code(call_pc)%items(2)=old
    p%code(call_pc)%items(3)=old
    if(valid_detached_record_vector_result(p,root))stop 8
    print '(a)','four malformed allocatable detached copy associations rejected'
end program
