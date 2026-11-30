program owning_optional_out_guards
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    implicit none
    type(program_t) :: p
    type(diagnostic_t) :: d
    character(:),allocatable :: source
    character(4096) :: path
    integer :: n,i,s,scope,which,omitted,actual
    call get_command_argument(1,path)
    inquire(file=trim(path),size=n)
    if(n<1)stop 1
    allocate(character(n)::source)
    open(10,file=trim(path),status='old',access='stream',form='unformatted')
    read(10)source
    close(10)
    do which=1,8
        call parse_subset(source,p,d)
        if(d%code/=0)then
            if(allocated(d%message))print *,d%message
            stop 2
        end if
        s=0
        do i=1,p%ns
            if(valid_optional_intrinsic_owning_out_dummy(p,i))s=i
        end do
        if(s==0)stop 3
        scope=p%symbols(s)%scope
        select case(which)
        case(2);p%symbols(s)%is_optional=.false.
        case(3);p%symbols(s)%is_allocatable=.false.
        case(4);p%symbols(s)%dummy_intent=3
        case(5);p%symbols(s)%is_target=.true.
        case(6);p%procedures(scope)%args(2)=p%procedures(scope)%args(1)
        case(7);p%symbols(s)%assumed_size=.true.
        case(8)
            omitted=0;actual=0
            do i=1,p%nc
                if(p%code(i)%op/=op_call.or.p%code(i)%scope/=0.or.p%code(i)%symbol/=scope)cycle
                if(.not.allocated(p%code(i)%items))stop 6
                if(size(p%code(i)%items)/=2)stop 7
                if(p%code(i)%items(2)==0)then
                    omitted=i
                else if(actual==0)then
                    actual=p%code(i)%items(2)
                end if
            end do
            if(omitted==0.or.actual==0)stop 8
            p%code(omitted)%items(2)=actual
        end select
        if(valid_optional_intrinsic_owning_out_dummy(p,s).neqv.(which==1.or.which==8))stop 4
        call verify_frontend(source,p,d)
        if((d%code==0).neqv.(which==1))then
            if(allocated(d%message))print *,d%message
            stop 5
        end if
    end do
    print '(a)','optional intrinsic owning OUT: 8 native provenance cases passed'
end program
