program redundant_top_save_guards
    use, intrinsic :: iso_fortran_env, only: int64
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    implicit none
    type(program_t) :: p
    type(diagnostic_t) :: d
    character(:),allocatable :: source
    character(4096) :: path
    integer :: n,i,s,which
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
            if(p%symbols(i)%name=='flags')s=i
        end do
        if(s==0)stop 3
        if(.not.valid_redundant_top_save(p,s).or.p%symbols(s)%is_saved)stop 4
        select case(which)
        case(2);p%symbols(s)%is_target=.true.
        case(3);p%symbols(s)%is_saved=.true.
        case(4);p%symbols(s)%is_automatic=.true.
        case(5);p%symbols(s)%rank=4
        case(6);p%symbols(s)%upper_bound3=1_int64
        end select
        if(valid_redundant_top_save(p,s).neqv.(which==1))stop 5
        call verify_frontend(source,p,d)
        if((d%code==0).neqv.(which==1))stop 6
    end do
    print '(a)','redundant top-level SAVE: 6 native checks passed'
end program
