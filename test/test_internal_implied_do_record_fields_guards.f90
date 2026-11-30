program test_internal_implied_do_record_fields_guards
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_runtime, only: execute_program
    implicit none
    type(program_t) :: p
    type(diagnostic_t) :: d
    character(:), allocatable :: src
    character(4096) :: path
    integer :: i, n, pc, owner, ids(16), nf, roots(4), old, b

    call get_command_argument(1,path)
    inquire(file=trim(path),size=n)
    if (n<1) stop 1
    allocate(character(n)::src)
    open(10,file=trim(path),status='old',access='stream',form='unformatted')
    read(10) src
    close(10)
    call parse_subset(src,p,d)
    if (d%code/=0) stop 2
    pc=0
    do i=1,p%nc
        if (.not.valid_internal_input_do(p,p%code(i),owner,ids,nf)) cycle
        if (owner/=0.and.nf==3) then
            pc=i
            exit
        end if
    end do
    if (pc==0) stop 3
    if (any(ids(:3)/=[3,2,1]).or.any(ids(4:)/=0)) stop 4
    roots=p%code(pc)%items
    p%code(pc)%items=[roots(1),roots(3),roots(4),roots(2)]
    if (.not.valid_internal_input_do(p,p%code(pc),owner,ids,nf)) stop 5
    if (any(ids(:3)/=[2,1,3]).or.nf/=3) stop 6
    p%code(pc)%items=[roots(1),roots(2),roots(2),roots(4)]
    if (valid_internal_read(p,p%code(pc))) stop 7
    p%code(pc)%items=roots
    old=p%expressions(roots(2))%symbol
    p%expressions(roots(2))%symbol=17
    if (valid_internal_read(p,p%code(pc))) stop 8
    p%expressions(roots(2))%symbol=old
    old=p%expressions(roots(2))%real_kind
    p%expressions(roots(2))%real_kind=4
    if (valid_internal_read(p,p%code(pc))) stop 9
    p%expressions(roots(2))%real_kind=old
    b=p%expressions(roots(2))%left
    p%expressions(b)%parenthesized=.true.
    if (valid_internal_read(p,p%code(pc))) stop 10
    p%expressions(b)%parenthesized=.false.
    p%symbols(owner)%dummy_intent=1
    if (valid_internal_read(p,p%code(pc))) stop 11
    call execute_program(p,d)
    if (d%code/=2) stop 12
    print '(a)','checked field order and six malformed implied-DO transfer guards'
end program
