program packed_child_result_guards
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    implicit none
    type(program_t) :: p
    type(diagnostic_t) :: d
    character(:),allocatable :: source
    character(4096) :: path
    integer :: n,i,f,r,t,c,dst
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
    if(d%code/=0)stop 3
    f=0;c=0
    do i=1,p%np
        if(p%procedures(i)%name=='make_lists')f=i
    end do
    if(f==0)stop 4
    r=p%procedures(f)%result_symbol;t=p%symbols(r)%typ-ty_derived_base
    if(.not.valid_packed_child_owner_type(p,t).or.valid_compound_owning_vector_type(p,t))stop 5
    if(.not.valid_compound_allocatable_result(p,r,f))stop 6
    do i=1,p%nc
        if(valid_flat_record_result_assignment(p,p%code(i)))c=i
    end do
    if(c==0)stop 7
    dst=p%code(c)%symbol
    if(.not.valid_local_packed_child_vector(p,dst,0))stop 8
    p%symbols(r)%is_target=.true.
    if(valid_compound_allocatable_result(p,r,f).or.valid_flat_record_result_assignment(p,p%code(c)))stop 9
    p%symbols(r)%is_target=.false.
    p%symbols(dst)%is_pointer=.true.
    if(valid_flat_record_result_assignment(p,p%code(c)))stop 10
    p%symbols(dst)%is_pointer=.false.
    p%derived_types(t)%component_allocatable(1)=.false.
    if(valid_packed_child_owner_type(p,t).or.valid_flat_record_result_assignment(p,p%code(c)))stop 11
    p%derived_types(t)%component_allocatable(1)=.true.
    p%procedures(f)%result_symbol=0
    if(valid_compound_allocatable_result(p,r,f))stop 12
    print '(a)','packed child result and receiver require exact ownership, no alias, and direct assignment'
end program
