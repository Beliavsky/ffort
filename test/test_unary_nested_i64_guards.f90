program unary_nested_i64_guards
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_runtime, only: execute_program
    implicit none
    type(program_t) :: p
    type(diagnostic_t) :: d
    character(:), allocatable :: src
    character(4096) :: path
    integer :: i, n, f, a, r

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
        if(p%procedures(i)%name=='stamp_key')f=i
    end do
    if(f<1)stop 3
    a=p%procedures(f)%args(1)
    r=p%procedures(f)%result_symbol
    if(.not.valid_required_nested_record_dummy(p,a))stop 4
    call execute_program(p,d,procedure_index=f,argument_values=[value_t()])
    if(d%code/=2)stop 5
    if(index(d%message,'required nested record requires a validated private caller binding')==0)stop 6
    p%procedures(f)%args(1)=0
    if(valid_required_nested_record_dummy(p,a))stop 7
    p%procedures(f)%args(1)=a
    p%symbols(r)%real_kind=4
    if(valid_required_nested_record_dummy(p,a))stop 8
    p%symbols(r)%real_kind=8
    p%symbols(r)%rank=1
    if(valid_required_nested_record_dummy(p,a))stop 9
    p%symbols(r)%rank=0
    p%symbols(r)%is_pointer=.true.
    if(valid_required_nested_record_dummy(p,a))stop 10
    p%symbols(r)%is_pointer=.false.
    p%procedures(f)%has_impure_prefix=.true.
    if(valid_required_nested_record_dummy(p,a))stop 11
    p%procedures(f)%has_impure_prefix=.false.
    p%symbols(a)%dummy_intent=3
    if(valid_required_nested_record_dummy(p,a))stop 12
    p%symbols(a)%dummy_intent=1
    if(.not.valid_required_nested_record_dummy(p,a))stop 13
    print '(a)','unary nested reader private ingress and malformed signatures guarded'
end program
