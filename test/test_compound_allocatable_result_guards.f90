program compound_allocatable_result_guards
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    implicit none
    type(program_t) :: p
    type(diagnostic_t) :: d
    character(:), allocatable :: src
    character(4096) :: path
    integer :: n,j,s,f,c,x,unrelated
    type(symbol_t) :: saved
    call get_command_argument(1,path)
    inquire(file=trim(path),size=n)
    if(n<1)stop 1
    allocate(character(n)::src)
    open(10,file=trim(path),status='old',access='stream',form='unformatted')
    read(10)src
    close(10)
    call parse_subset(src,p,d)
    if(d%code/=0)stop 2
    call verify_frontend(src,p,d)
    if(d%code/=0)stop 3
    f=0;c=0
    do j=1,p%np
        if(p%procedures(j)%name=='new_frames')f=j
    end do
    if(f<1)stop 4
    s=p%procedures(f)%result_symbol
    do j=1,p%nc
        if(valid_flat_record_result_assignment(p,p%code(j)))c=j
    end do
    if(c<1.or.s<1)stop 5
    x=p%code(c)%symbol
    if(.not.valid_compound_allocatable_result(p,s,f))stop 6
    unrelated=0
    do j=1,p%ns
        if(p%symbols(j)%scope==f.and.p%symbols(j)%name=='seed')unrelated=j
    end do
    if(unrelated<1)stop 14
    saved=p%symbols(unrelated)
    p%symbols(unrelated)=p%symbols(s)
    if(valid_compound_allocatable_result(p,unrelated,f))stop 15
    p%symbols(unrelated)=saved
    if(valid_compound_owning_target_dummy(p,s))stop 7
    if(valid_local_compound_owning_vector(p,s,f))stop 8
    p%procedures(f)%result_symbol=0
    if(valid_compound_allocatable_result(p,s,f).or.valid_flat_record_result_assignment(p,p%code(c)))stop 9
    p%procedures(f)%result_symbol=s
    p%symbols(s)%is_pointer=.true.
    if(valid_compound_allocatable_result(p,s,f))stop 10
    p%symbols(s)%is_pointer=.false.
    p%symbols(s)%assumed_size=.true.
    if(valid_compound_allocatable_result(p,s,f))stop 13
    p%symbols(s)%assumed_size=.false.
    p%symbols(x)%is_target=.true.
    if(valid_flat_record_result_assignment(p,p%code(c)))stop 11
    p%symbols(x)%is_target=.false.
    d=diagnostic_t()
    call verify_frontend(src,p,d)
    if(d%code/=0)stop 12
    print '(a)','detached compound RESULT exact identity, pointer and non-private receiver guards passed'
end program
