program native_guards
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_runtime, only: execute_program
    implicit none
    type(program_t) :: p
    type(diagnostic_t) :: d
    character(:), allocatable :: src
    character(4096) :: path
    integer :: n, i, f, s, root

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
    f=0
    do i=1,p%np
        if(p%procedures(i)%name=='relay')f=i
    end do
    if(f<1)stop 3
    s=p%procedures(f)%args(1)
    if(.not.valid_required_nested_record_dummy(p,s))stop 4
    if(valid_optional_nested_record_dummy(p,s))stop 5
    call execute_program(p,d,procedure_index=f,argument_values=[value_t()])
    if(d%code/=2)stop 6
    if(index(d%message,'required nested record requires a validated private caller binding')==0)stop 7
    if(.not.valid_record_component_uses(p))stop 8
    root=0
    do i=1,p%ne
        if(valid_required_nested_record_ref(p,i))then
            root=i
            exit
        end if
    end do
    if(root<1)stop 9
    p%expressions(root)%parenthesized=.true.
    if(valid_record_component_uses(p))stop 10
    print '(a)','required nested-record raw ingress and malformed reference guarded'
end program
