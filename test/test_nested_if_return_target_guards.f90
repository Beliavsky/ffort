program nested_if_return_target_guards
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program
    implicit none
    type(program_t) :: p
    type(diagnostic_t) :: d
    character(:),allocatable :: source
    character(4096) :: path
    integer :: n,i,b,g,which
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
        b=0;g=0
        do i=1,p%nc
            if(p%code(i)%statement_label==40)b=i
            if(p%code(i)%op==op_goto.and.p%code(i)%a==40)g=i
        end do
        if(b==0.or.g==0)stop 3
        if(.not.valid_labeled_if_return(p,b).or..not.valid_goto_metadata(p))stop 4
        select case(which)
        case(2)
            ! Redirect the false condition into RETURN instead of past it.
            p%code(b)%target=b+1
        case(3)
            ! The GO TO must target the opener, not skip condition evaluation.
            p%code(b)%goto_label=.false.;p%code(b)%statement_label=0
            p%code(b+1)%goto_label=.true.;p%code(b+1)%statement_label=40
            p%code(g)%target=b+1
        case(4)
            p%code(b+1)%line=p%code(b)%line+1
        case(5)
            p%expressions(p%code(b)%a)%typ=ty_integer
        case(6)
            p%code(b+1)%a=p%code(b)%a
        end select
        if(valid_goto_metadata(p).neqv.(which==1))stop 5
        call verify_frontend(source,p,d)
        if((d%code==0).neqv.(which==1))stop 6
        d=diagnostic_t()
        call execute_program(p,d)
        if((d%code==0).neqv.(which==1))stop 7
    end do
    print '(a)','nested logical IF/RETURN label: 6 native checks passed'
end program
