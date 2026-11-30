program saved_real_initializer_guards
    use, intrinsic :: iso_fortran_env, only: int64, real64
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program
    implicit none
    type(program_t) :: p
    type(diagnostic_t) :: d
    character(:),allocatable :: source
    character(4096) :: path
    integer :: n,i,s,e,which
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
            if(p%symbols(i)%name=='coeff')then
                s=i
                exit
            end if
        end do
        if(s==0)stop 3
        if(.not.valid_saved_fixed_vector(p,s))stop 4
        e=p%symbols(s)%initializer_expr
        select case(which)
        case(2);p%symbols(s)%constant_values(3)%r=30.0_real64
        case(3);p%symbols(s)%constant_values(3)%real_kind=4
        case(4);p%expressions(e)%args(2)=e
        case(5);p%symbols(s)%upper_bound=0_int64
        case(6);p%symbols(s)%is_target=.true.
        end select
        call verify_frontend(source,p,d)
        if((d%code==0).neqv.(which==1))stop 5
        d=diagnostic_t()
        call execute_program(p,d)
        if((d%code==0).neqv.(which==1))stop 6
        if(which==1)then
            ! A second execute_program gets a fresh bank, not a global static.
            call execute_program(p,d)
            if(d%code/=0)stop 7
        else if(which==2)then
            if(.not.allocated(d%message))stop 8
            if(index(d%message,'SAVE vector initializer cache differs')==0)stop 9
        end if
    end do
    print '(a)','saved REAL initializer: 6 native checks passed'
end program
