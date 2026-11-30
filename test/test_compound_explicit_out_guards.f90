program compound_explicit_out_guards
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    implicit none
    type(program_t) :: p
    type(diagnostic_t) :: d
    character(:),allocatable :: source
    character(4096) :: path
    integer :: n,i,f,shape,owner,bound,callsite,shape_slot,output_slot,g
    type(expr_t) :: saved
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
    f=0;callsite=0;shape_slot=0;output_slot=0
    do i=1,p%np
        if(p%procedures(i)%name=='populate')f=i
    end do
    if(f<1)stop 4
    output_slot=1;shape_slot=2
    owner=p%procedures(f)%args(output_slot);shape=p%procedures(f)%args(shape_slot)
    if(.not.valid_compound_series_out(p,owner).or.series_explicit_size_formal(p,owner)/=shape)stop 5
    do i=1,p%nc
        if(p%code(i)%op==op_call.and.p%code(i)%symbol==f)callsite=i
    end do
    if(callsite<1)stop 6
    if(.not.valid_series_explicit_out_actual(p,p%code(callsite)%items(output_slot),owner,0))stop 7
    if(.not.valid_compound_series_char_actual(p,p%code(callsite)%items(shape_slot),0))stop 8
    p%symbols(shape)%is_optional=.true.
    if(valid_compound_series_out(p,owner))stop 9
    p%symbols(shape)%is_optional=.false.
    p%symbols(owner)%is_target=.false.
    if(valid_compound_series_out(p,owner))stop 10
    p%symbols(owner)%is_target=.true.
    bound=p%symbols(owner)%upper_expr
    saved=p%expressions(bound)
    p%expressions(bound)%generic_id=1
    if(valid_compound_series_out(p,owner))stop 11
    p%expressions(bound)=saved
    g=0
    do i=1,p%ng
        if(p%generics(i)%name=='size')g=i
    end do
    if(g==0)stop 14
    p%expressions(bound)%kind=ex_user_call
    p%expressions(bound)%generic_id=g
    if(.not.valid_pending_compound_series_out(p,owner).or.valid_compound_series_out(p,owner))stop 15
    p%expressions(bound)%symbol=f
    if(valid_pending_compound_series_out(p,owner).or.valid_compound_series_out(p,owner))stop 16
    p%expressions(bound)=saved
    i=p%code(callsite)%items(shape_slot)
    p%expressions(i)%parenthesized=.true.
    if(valid_compound_series_char_actual(p,i,0))stop 12
    call verify_frontend(source,p,d)
    if(d%code==0)stop 13
    print '(a)','explicit compound TARGET OUT validates source slot, fresh bound, and writable profile'
end program
