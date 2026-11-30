program derived_unary_sign_guards
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    implicit none
    type(program_t) :: p
    type(diagnostic_t) :: d
    character(:), allocatable :: src
    character(4096) :: path
    integer :: n, j, unary_plus, unary_minus, binary_minus, original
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
    call verify_frontend(src,p,d)
    if(d%code/=0)then
        print *,d%message
        stop 3
    end if
    unary_plus=0;unary_minus=0;binary_minus=0
    do j=1,p%ne
        if(p%expressions(j)%kind/=ex_user_call.or..not.allocated(p%expressions(j)%args))cycle
        if(p%expressions(j)%op=='+'.and.size(p%expressions(j)%args)==1)unary_plus=j
        if(p%expressions(j)%op=='-'.and.size(p%expressions(j)%args)==1)unary_minus=j
        if(p%expressions(j)%op=='-'.and.size(p%expressions(j)%args)==2)binary_minus=j
    end do
    if(min(unary_plus,unary_minus,binary_minus)==0)stop 4
    original=p%expressions(unary_plus)%column
    p%expressions(unary_plus)%column=original+1
    call verify_frontend(src,p,d)
    if(d%code==0.or.index(d%message,'independently attested bare identifier')==0)stop 5
    p%expressions(unary_plus)%column=original
    original=p%expressions(unary_minus)%column
    p%expressions(unary_minus)%column=original+1
    d=diagnostic_t()
    call verify_frontend(src,p,d)
    if(d%code==0.or.index(d%message,'defined unary - source occurrence differs')==0)stop 6
    p%expressions(unary_minus)%column=original
    original=p%expressions(unary_minus)%symbol
    p%expressions(unary_minus)%symbol=p%expressions(binary_minus)%symbol
    d=diagnostic_t()
    call verify_frontend(src,p,d)
    if(d%code==0.or.index(d%message,'function argument count differs')==0)then
        print *,d%code,' ',d%message
        stop 7
    end if
    p%expressions(unary_minus)%symbol=original
    d=diagnostic_t()
    call verify_frontend(src,p,d)
    if(d%code/=0)stop 8
    print '(a)','unary sign occurrences and unary/binary binding guarded'
end program
