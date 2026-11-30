program owning_out_scalar_upper_guards
    use, intrinsic :: iso_fortran_env, only: int64
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    implicit none
    type(program_t) :: p
    type(diagnostic_t) :: d
    character(:),allocatable :: source
    character(4096) :: path
    integer :: n,i,s,f,r,which
    call get_command_argument(1,path)
    inquire(file=trim(path),size=n)
    if(n<1)stop 1
    allocate(character(n)::source)
    open(10,file=trim(path),status='old',access='stream',form='unformatted')
    read(10)source
    close(10)
    do which=1,6
        call parse_subset(source,p,d)
        if(d%code/=0)then
            if(allocated(d%message))print *,d%message
            stop 2
        end if
        s=0
        do i=1,p%ns
            if(owning_out_scalar_upper_formal(p,i)>0)s=i
        end do
        if(s==0)stop 3
        f=owning_out_scalar_upper_formal(p,s)
        r=p%symbols(s)%upper_expr
        select case(which)
        case(2);p%symbols(s)%lower_bound=1_int64
        case(3);p%symbols(f)%is_optional=.true.
        case(4);p%symbols(f)%dummy_intent=3
        case(5);p%symbols(s)%is_target=.true.
        case(6);p%expressions(r)%rank=1
        end select
        if((owning_out_scalar_upper_formal(p,s)>0).neqv.(which==1))stop 4
        call verify_frontend(source,p,d)
        if((d%code==0).neqv.(which==1))then
            if(allocated(d%message))print *,d%message
            stop 5
        end if
    end do
    print '(a)','scalar bound explicit owning OUT: 6 native provenance checks passed'
end program
