program nested_if_goto_target_guards
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    implicit none
    type(program_t) :: p
    type(diagnostic_t) :: d
    character(:),allocatable :: source
    character(4096) :: path
    integer :: n,i,b,g,t,which
    call get_command_argument(1,path)
    inquire(file=trim(path),size=n)
    if(n<1)stop 1
    allocate(character(n)::source)
    open(10,file=trim(path),status='old',access='stream',form='unformatted')
    read(10)source
    close(10)
    do which=1,5
        call parse_subset(source,p,d)
        if(d%code/=0)stop 2
        b=0;g=0;t=0
        do i=1,p%nc
            if(p%code(i)%statement_label==60)b=i
            if(p%code(i)%op==op_goto.and.p%code(i)%a==60)g=i
            if(p%code(i)%statement_label==70)t=i
        end do
        if(min(b,g,t)<1)stop 3
        if(.not.valid_goto_metadata(p))stop 4
        select case(which)
        case(2)
            p%code(b)%target=b+1
        case(3)
            p%code(b+1)%line=p%code(b)%line+1
        case(4)
            p%code(g)%target=b+1
        case(5)
            ! Plausible same-arm label with valid IR, but not the source target.
            ! Preserve an incoming edge to label 50 from elsewhere if needed by
            ! moving only the forward branch from label 60 to 70.
            p%code(g)%a=70;p%code(g)%target=t
            ! Label 60 still needs an incoming edge; transfer the original
            ! forward-to-70 branch to 60, so the forged graph is structurally legal.
            do i=1,g-1
                if(p%code(i)%op/=op_goto.or.p%code(i)%a/=70)cycle
                p%code(i)%a=60;p%code(i)%target=b
                exit
            end do
            if(.not.valid_goto_metadata(p))stop 5
        end select
        if(which>=2.and.which<=4)then
            if(valid_goto_metadata(p))stop 6
        end if
        call verify_frontend(source,p,d)
        if((d%code==0).neqv.(which==1))stop 7
    end do
    print '(a)','nested logical IF/GO TO: 5 native checks passed'
end program
