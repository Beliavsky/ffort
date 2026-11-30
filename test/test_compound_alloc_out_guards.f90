program compound_alloc_out_guards
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    implicit none
    type(program_t) :: p
    type(diagnostic_t) :: d
    character(:), allocatable :: src
    character(4096) :: path
    integer :: n,j,s,scope,actual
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
    s=0;actual=0
    do j=1,p%ns
        if(p%symbols(j)%name=='df_vec')s=j
    end do
    if(s<1)stop 4
    scope=p%symbols(s)%scope
    do j=1,p%nc
        if(p%code(j)%op/=op_call.or.p%code(j)%symbol/=scope)cycle
        if(.not.allocated(p%code(j)%items))cycle
        if(size(p%code(j)%items)/=2)cycle
        actual=p%code(j)%items(1)
    end do
    if(actual<1)stop 5
    if(.not.valid_compound_owning_out_dummy(p,s).or..not.valid_intrinsic_owning_writable_actual(p,actual,s,0))stop 6
    p%symbols(s)%is_optional=.true.
    call expect_reject(7)
    p%symbols(s)%is_optional=.false.
    p%symbols(s)%dummy_intent=3
    call expect_reject(8)
    p%symbols(s)%dummy_intent=2
    p%symbols(s)%lower_bound=0
    call expect_reject(9)
    p%symbols(s)%lower_bound=1
    p%expressions(actual)%parenthesized=.true.
    if(valid_intrinsic_owning_writable_actual(p,actual,s,0))stop 10
    p%expressions(actual)%parenthesized=.false.
    p%symbols(s)%is_target=.true.
    d=diagnostic_t()
    call verify_frontend(src,p,d)
    if(d%code==0)stop 11
    p%symbols(s)%is_target=.false.
    d=diagnostic_t()
    call verify_frontend(src,p,d)
    if(d%code/=0)stop 12
    print '(a)','compound ALLOCATABLE OUT mode, bounds, exact source and whole private actual guards passed'
contains
    subroutine expect_reject(stat)
        integer,intent(in)::stat
        if(valid_compound_owning_out_dummy(p,s).or.valid_intrinsic_owning_writable_actual(p,actual,s,0))stop stat
        d=diagnostic_t()
        call verify_frontend(src,p,d)
        if(d%code==0)stop stat
    end subroutine
end program
