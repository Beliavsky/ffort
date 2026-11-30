program guarded_scalar_nested_result
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_runtime, only: execute_program
    implicit none
    type(program_t)::p
    type(diagnostic_t)::diag
    type(instruction_t)::original
    character(:),allocatable::src
    character(4096)::path
    integer::n,pc,i,f,rx,arg,c,whole

    call get_command_argument(1,path)
    inquire(file=trim(path),size=n)
    if(n<1) stop 1
    allocate(character(n)::src)
    open(10,file=trim(path),status='old',access='stream',form='unformatted')
    read(10) src
    close(10)
    call parse_subset(src,p,diag)
    if(diag%code/=0) then
        print *,diag%message
        stop 2
    end if
    pc=0;whole=0
    do i=1,p%nc
        if(.not.valid_nested_scalar_result_store(p,p%code(i)))cycle
        if(p%code(i)%component>0) then
            pc=i
        else
            whole=i
        end if
    end do
    if(pc<1.or.whole<1)stop 3
    original=p%code(pc)
    f=original%scope
    rx=original%a
    arg=p%expressions(rx)%args(1)
    if(.not.valid_record_component_uses(p))stop 4

    p%code(pc)%component=2
    if(valid_nested_scalar_result_store(p,p%code(pc)).or.valid_record_component_uses(p))stop 5
    p%code(pc)=original
    p%code(pc)%b=arg
    if(valid_nested_scalar_result_store(p,p%code(pc)).or.valid_record_component_uses(p))stop 6
    p%code(pc)=original
    p%expressions(arg)%rank=1
    if(valid_nested_scalar_result_store(p,p%code(pc)).or.valid_record_component_uses(p))stop 7
    p%expressions(arg)%rank=0
    p%expressions(rx)%parenthesized=.true.
    if(valid_nested_scalar_result_store(p,p%code(pc)).or.valid_record_component_uses(p))stop 8
    p%expressions(rx)%parenthesized=.false.
    p%symbols(original%symbol)%is_target=.true.
    if(valid_nested_scalar_result_store(p,p%code(pc)).or.valid_record_component_uses(p))stop 9
    p%symbols(original%symbol)%is_target=.false.
    p%procedures(f)%has_impure_prefix=.true.
    if(valid_nested_scalar_result_store(p,p%code(pc)).or.valid_record_component_uses(p))stop 10
    p%procedures(f)%has_impure_prefix=.false.
    c=p%expressions(p%code(whole)%a)%args(1)
    p%expressions(c)%rank=1
    if(valid_nested_scalar_result_store(p,p%code(whole)).or.valid_record_component_uses(p))stop 11
    call execute_program(p,diag)
    if(diag%code/=2)stop 12
    print '(a)','seven malformed nested scalar assignment paths rejected before execution'
end program
