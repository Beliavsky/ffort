program test_nested_dynamic_record_write_guards
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_runtime, only: execute_program
    implicit none
    type(program_t) :: p
    type(diagnostic_t) :: d
    character(:), allocatable :: src
    character(4096) :: path
    integer :: i, n, pc, scope, root, typ, child, slot, s, old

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
       if (p%code(i)%op/=op_print) cycle
       if (.not.allocated(p%code(i)%items)) cycle
       do slot=1,size(p%code(i)%items)
          if (.not.valid_dynamic_nested_record_element(p,p%code(i)%items(slot),p%code(i)%scope,n)) cycle
          root=p%code(i)%items(slot)
          pc=i
          exit
       end do
       if (pc/=0) exit
    end do
    if (pc==0.or.n/=8) stop 3
    scope=p%code(pc)%scope
    if (dynamic_formatted_record_width(p,p%code(pc),root)/=8) stop 4
    typ=p%expressions(root)%typ-ty_derived_base
    child=p%derived_types(typ)%component_types(1)-ty_derived_base
    p%derived_types(child)%write_procedure=scope
    if (dynamic_formatted_record_width(p,p%code(pc),root)/=0) stop 5
    p%derived_types(child)%write_procedure=0
    p%derived_types(typ)%write_binding='forged'
    if (dynamic_formatted_record_width(p,p%code(pc),root)/=0) stop 6
    p%derived_types(typ)%write_binding=''
    p%expressions(root)%parenthesized=.true.
    if (dynamic_formatted_record_width(p,p%code(pc),root)/=0) stop 7
    p%expressions(root)%parenthesized=.false.
    p%code(pc)%a=p%code(pc)%format_expr
    if (dynamic_formatted_record_width(p,p%code(pc),root)/=0) stop 8
    p%code(pc)%a=0
    s=p%expressions(root)%symbol
    old=p%symbols(s)%dummy_intent
    p%symbols(s)%dummy_intent=2
    if (dynamic_formatted_record_width(p,p%code(pc),root)/=0) stop 9
    p%symbols(s)%dummy_intent=old
    p%code(pc)%advance_mode=1
    if (dynamic_formatted_record_width(p,p%code(pc),root)/=0) stop 10
    call execute_program(p,d)
    if (d%code/=2) stop 11
    print '(a)','checked flattened width and six malformed dynamic WRITE guards'
end program
