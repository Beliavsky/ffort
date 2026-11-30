program forward_compound_bound_guards
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    implicit none
    type(program_t) :: p
    type(diagnostic_t) :: d
    character(:),allocatable :: src
    character(4096) :: path
    integer :: n,j,root,sym,proc,dummy,actual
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
    sym=0
    do j=1,p%ns
        if(p%symbols(j)%name=='work')sym=j
    end do
    if(sym<1)stop 4
    root=p%symbols(sym)%upper_expr
    if(.not.valid_compound_integer_generic_call(p,root,require_bound=.true.))stop 5
    proc=p%expressions(root)%symbol
    actual=p%expressions(root)%args(1)
    dummy=p%procedures(proc)%args(1)
    p%symbols(dummy)%dummy_intent=3
    call expect_reject(6)
    p%symbols(dummy)%dummy_intent=1
    p%expressions(actual)%parenthesized=.true.
    call expect_reject(7)
    p%expressions(actual)%parenthesized=.false.
    p%procedures(proc)%is_pure=.false.
    call expect_reject(8)
    p%procedures(proc)%is_pure=.true.
    p%expressions(root)%rank=1
    call expect_reject(9)
    p%expressions(root)%rank=0
    p%expressions(root)%op='size'
    call expect_reject(10)
    p%expressions(root)%op=''
    p%symbols(sym)%upper_bound=1
    call expect_reject(11)
    p%symbols(sym)%upper_bound=0
    d=diagnostic_t()
    call verify_frontend(src,p,d)
    if(d%code/=0)stop 12
    print '(a)','forward compound bound nominal mode, shape, provenance, and cache mutations guarded'
contains
    subroutine expect_reject(stat)
        integer,intent(in)::stat
        if(valid_compound_integer_generic_call(p,root,require_bound=.true.))stop stat
        d=diagnostic_t()
        call verify_frontend(src,p,d)
        if(d%code==0)stop stat
    end subroutine
end program
