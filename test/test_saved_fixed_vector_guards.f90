program saved_fixed_vector_guards
    use, intrinsic :: iso_fortran_env, only: int64
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program
    implicit none
    type(program_t) :: p
    type(diagnostic_t) :: d
    character(:),allocatable :: source
    character(4096) :: path
    integer :: n,i,s,f,k,store,which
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
            if(.not.valid_saved_fixed_vector(p,i))cycle
            if(s==0)s=i
        end do
        if(s==0)stop 3
        f=p%symbols(s)%scope
        store=0
        do i=1,p%nc
            if(valid_saved_vector_cell_store(p,p%code(i)).and.p%code(i)%symbol==s)store=i
        end do
        if(store==0)stop 4
        select case(which)
        case(1)
            call verify_frontend(source,p,d)
            if(d%code/=0)stop 5
            call execute_program(p,d)
            if(d%code/=0)stop 12
            k=0
            do i=1,p%ne
                if(p%expressions(i)%kind/=ex_user_call.or.p%expressions(i)%symbol/=f)cycle
                if(.not.allocated(p%expressions(i)%args))stop 13
                if(size(p%expressions(i)%args)/=3)stop 14
                k=p%expressions(i)%args(2)
                exit
            end do
            if(k<1.or.k>p%ne)stop 15
            if(p%expressions(k)%kind/=ex_literal.or.p%expressions(k)%value%tag/=ty_logical)stop 16
            p%expressions(k)%value%l=.false.
            call execute_program(p,d)
            if(d%code==0.or..not.allocated(d%message))stop 17
            if(index(d%message,'read of uninitialized array element pp')==0)then
                print *,d%message
                stop 18
            end if
        case(2)
            p%symbols(s)%is_target=.true.
        case(3)
            p%symbols(s)%is_automatic=.true.
        case(4)
            p%procedures(f)%is_recursive=.true.
        case(5)
            p%symbols(s)%upper_bound=36_int64
        case(6)
            p%code(store)%b=0
            if(valid_saved_vector_cell_store(p,p%code(store)))stop 6
        case(7)
            p%code(store)%scope=0
            if(valid_saved_vector_cell_store(p,p%code(store)))stop 7
        case(8)
            do i=1,p%ns
                if(.not.valid_saved_fixed_vector(p,i))cycle
                k=p%symbols(i)%upper_expr
                p%expressions(k)%value%i=600000_int64
                p%symbols(i)%upper_bound=600000_int64
            end do
            call execute_program(p,d)
            if(d%code==0.or..not.allocated(d%message))stop 8
            if(index(d%message,'total array element limit exceeded')==0)then
                print *,d%message
                stop 9
            end if
        end select
        if(which>=2.and.which<=7)then
            if(which<=5.and.valid_saved_fixed_vector(p,s))stop 10
            call verify_frontend(source,p,d)
            if(d%code==0)stop 11
        end if
    end do
    print '(a)','fixed SAVE vector: 8 native cases passed'
end program
